import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// A lock held with [AppLocks.tryHold]; give it back with [release].
///
/// It stays held, however long the holder works, until [release]: it is
/// kept alive by itself, so only a holder that was killed leaves it stale.
abstract interface class AppLockLease {
  Future<void> release();
}

/// A lock could not be taken although nobody was seen holding it: its lock
/// file could not be created, for example because the device storage is
/// full.
class AppLockUnavailable implements Exception {
  const AppLockUnavailable(this.cause);

  /// Why the last try failed.
  final FileSystemException cause;

  // Without the path, which names the Account.
  @override
  String toString() =>
      'AppLockUnavailable (OS error ${cause.osError?.errorCode})';
}

/// Named locks that hold across the app's isolates: the app's own and the
/// background run's. Both work on one Account's upload queue and Watched
/// Folders, and must not do so at the same moment (device seam).
///
/// A lock its holder never gave back (the process was killed) counts as
/// free once it is older than its stale time.
abstract interface class AppLocks {
  /// Runs [action] while holding the lock [name], waiting for it first.
  /// The lock stays held however long [action] runs.
  ///
  /// A held lock is waited for however long that takes. Throws
  /// [AppLockUnavailable], without running [action], when the lock keeps
  /// failing although nobody holds it.
  Future<T> hold<T>(String name, Future<T> Function() action);

  /// The lock [name] when it is free now; null when someone holds it, or
  /// when it cannot be taken for another reason: either way the work is
  /// left for later. For long work, such as sending the queue.
  Future<AppLockLease?> tryHold(String name);
}

/// [AppLocks] as lock files, created exclusively, in the app's support
/// directory. Creating a file that exists fails for every isolate and
/// process alike, so only one holds a lock at a time.
///
/// Each lock file holds its holder's token, so a holder only ever touches
/// its own lock. A stale lock is taken over while holding a second,
/// short-lived lock file (the takeover guard), so two isolates that both
/// found it stale never both take it. Only a stale file is deleted to take
/// it over: a missing one may be back, and held, a moment later.
class FileAppLocks implements AppLocks {
  FileAppLocks({
    Future<Directory> Function()? directory,
    this.staleAfter = const Duration(minutes: 2),
    this.retryEvery = const Duration(milliseconds: 20),
    this.maxFailures = 100,
    Random? random,
  }) : _directory = directory ?? _defaultDirectory,
       _random = random ?? Random.secure();

  /// After how long without being kept alive a lock counts as abandoned.
  /// A held lock is kept alive four times within it.
  final Duration staleAfter;

  final Duration retryEvery;

  /// How many times [hold] fails to create the lock file before it gives
  /// up: about two seconds' worth. One failure may be short-lived, such as
  /// on Windows while the file is just being deleted.
  final int maxFailures;

  /// After how long without a failure [hold] counts from the start again.
  /// Merely finding the lock held does not reset the count: on a full
  /// device, others that wait for the lock create its file for a moment too.
  static const _failuresForgottenAfter = Duration(seconds: 1);

  final Future<Directory> Function() _directory;
  final Random _random;

  static Future<Directory> _defaultDirectory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}locks');
  }

  Future<File> _file(String name) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}$name.lock');
  }

  String _newToken() => [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  @override
  Future<T> hold<T>(String name, Future<T> Function() action) async {
    var failures = 0;
    final sinceFailure = Stopwatch()..start();
    while (true) {
      AppLockLease? lease;
      try {
        lease = await _take(name);
      } on FileSystemException catch (error) {
        if (sinceFailure.elapsed > _failuresForgottenAfter) failures = 0;
        sinceFailure.reset();
        if (++failures >= maxFailures) throw AppLockUnavailable(error);
      }
      if (lease != null) {
        try {
          return await action();
        } finally {
          await lease.release();
        }
      }
      await Future<void>.delayed(retryEvery);
    }
  }

  @override
  Future<AppLockLease?> tryHold(String name) async {
    try {
      return await _take(name);
    } on FileSystemException {
      return null;
    }
  }

  /// The lock [name]; null when someone holds it. Throws a
  /// [FileSystemException] when it could not be taken for another reason.
  Future<AppLockLease?> _take(String name) async {
    final file = await _file(name);
    try {
      if (await _create(file) case final lease?) return lease;
    } on FileSystemException {
      // Tried once more below, unless someone holds the lock.
    }
    switch (await _stateOf(file)) {
      case _LockFileState.missing:
        return _create(file);
      case _LockFileState.held:
        return null;
      case _LockFileState.stale:
        break;
    }
    // Only one isolate at a time takes over a stale lock, and it looks
    // again once it holds the guard: another may have taken it meanwhile.
    final guard = File('${file.path}.takeover');
    final guardLease = await _create(guard);
    if (guardLease == null) {
      // A taker was killed while taking over.
      if (await _stateOf(guard) == _LockFileState.stale) await _delete(guard);
      return null;
    }
    try {
      switch (await _stateOf(file)) {
        case _LockFileState.missing:
          break;
        case _LockFileState.held:
          return null;
        case _LockFileState.stale:
          await _delete(file);
      }
      return await _create(file);
    } finally {
      await guardLease.release();
    }
  }

  /// Creates [file] with a new token: the lease, or null when it exists.
  /// Throws a [FileSystemException] when it cannot be created or written.
  Future<_FileLease?> _create(File file) async {
    try {
      await file.create(exclusive: true);
    } on PathExistsException {
      return null;
    }
    final token = _newToken();
    try {
      await file.writeAsString(token, flush: true);
    } on FileSystemException {
      await _delete(file);
      rethrow;
    }
    return _FileLease(file, token, keepAliveEvery: staleAfter ~/ 4);
  }

  Future<_LockFileState> _stateOf(File file) async {
    try {
      final modified = await file.lastModified();
      return DateTime.now().difference(modified) > staleAfter
          ? _LockFileState.stale
          : _LockFileState.held;
    } on FileSystemException {
      // Released meanwhile.
      return _LockFileState.missing;
    }
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// What a lock file says about its lock.
enum _LockFileState {
  /// No file: free, but anyone may create it at any moment.
  missing,

  /// Kept alive by its holder.
  held,

  /// Not kept alive for the stale time: its holder was killed.
  stale,
}

class _FileLease implements AppLockLease {
  _FileLease(this._file, this._token, {required Duration keepAliveEvery}) {
    _alive = Timer.periodic(keepAliveEvery, (_) => unawaited(_keepAlive()));
  }

  final File _file;
  final String _token;
  late final Timer _alive;
  var _released = false;

  /// Whether the lock file still holds this lease's token: false once
  /// another holder took over a lock that looked abandoned.
  Future<bool> _owned() async {
    try {
      return await _file.readAsString() == _token;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _keepAlive() async {
    if (_released || !await _owned()) return;
    try {
      await _file.setLastModified(DateTime.now());
    } on FileSystemException {
      // Gone: taken over or released.
    }
  }

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    _alive.cancel();
    if (!await _owned()) return;
    await FileAppLocks._delete(_file);
  }
}

/// [AppLocks] within one isolate only: for stores used where nothing else
/// runs, and for tests, where the app and the background run share one
/// isolate.
class InProcessAppLocks implements AppLocks {
  final Set<String> _held = {};
  final Map<String, Completer<void>> _freed = {};

  /// The names held right now.
  Set<String> get held => Set.unmodifiable(_held);

  @override
  Future<T> hold<T>(String name, Future<T> Function() action) async {
    while (true) {
      final lease = await tryHold(name);
      if (lease != null) {
        try {
          return await action();
        } finally {
          await lease.release();
        }
      }
      await (_freed[name] ??= Completer<void>()).future;
    }
  }

  @override
  Future<AppLockLease?> tryHold(String name) async {
    if (!_held.add(name)) return null;
    return _InProcessLease(this, name);
  }

  void _release(String name) {
    _held.remove(name);
    _freed.remove(name)?.complete();
  }
}

class _InProcessLease implements AppLockLease {
  _InProcessLease(this._locks, this._name);

  final InProcessAppLocks _locks;
  final String _name;
  var _released = false;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    _locks._release(_name);
  }
}

/// The app's locks. Tests override it with in-memory ones.
final appLocksProvider = Provider<AppLocks>((ref) => FileAppLocks());
