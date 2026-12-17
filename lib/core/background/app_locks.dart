import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// A lock held with [AppLocks.tryHold]; give it back with [release].
abstract interface class AppLockLease {
  /// Tells that the holder is still at work, so a long hold does not look
  /// abandoned.
  Future<void> keepAlive();

  Future<void> release();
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
  Future<T> hold<T>(String name, Future<T> Function() action);

  /// The lock [name] when it is free now; null when someone holds it.
  /// For long work, such as sending the queue: kept alive with
  /// [AppLockLease.keepAlive].
  Future<AppLockLease?> tryHold(String name);
}

/// [AppLocks] as lock files, created exclusively, in the app's support
/// directory. Creating a file that exists fails for every isolate and
/// process alike, so only one holds a lock at a time.
class FileAppLocks implements AppLocks {
  FileAppLocks({
    Future<Directory> Function()? directory,
    this.staleAfter = const Duration(minutes: 2),
    this.retryEvery = const Duration(milliseconds: 20),
  }) : _directory = directory ?? _defaultDirectory;

  /// After how long without [AppLockLease.keepAlive] a lock counts as
  /// abandoned.
  final Duration staleAfter;

  final Duration retryEvery;
  final Future<Directory> Function() _directory;

  static Future<Directory> _defaultDirectory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}${Platform.pathSeparator}locks');
  }

  Future<File> _file(String name) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}$name.lock');
  }

  @override
  Future<T> hold<T>(String name, Future<T> Function() action) async {
    while (true) {
      final lease = await tryHold(name);
      if (lease != null) {
        // A long action, such as reading a Watched Folder, keeps its lock.
        final alive = Timer.periodic(
          staleAfter ~/ 4,
          (_) => unawaited(lease.keepAlive()),
        );
        try {
          return await action();
        } finally {
          alive.cancel();
          await lease.release();
        }
      }
      await Future<void>.delayed(retryEvery);
    }
  }

  @override
  Future<AppLockLease?> tryHold(String name) async {
    final file = await _file(name);
    try {
      await file.create(exclusive: true);
      return _FileLease(file);
    } on FileSystemException {
      if (!await _isStale(file)) return null;
      try {
        await file.delete();
      } on FileSystemException {
        // Another isolate took it over first.
      }
      try {
        await file.create(exclusive: true);
        return _FileLease(file);
      } on FileSystemException {
        return null;
      }
    }
  }

  Future<bool> _isStale(File file) async {
    try {
      final modified = await file.lastModified();
      return DateTime.now().difference(modified) > staleAfter;
    } on FileSystemException {
      // Released meanwhile: free.
      return true;
    }
  }
}

class _FileLease implements AppLockLease {
  _FileLease(this._file);

  final File _file;

  @override
  Future<void> keepAlive() async {
    try {
      await _file.setLastModified(DateTime.now());
    } on FileSystemException {
      // Gone: the next holder took over an abandoned-looking lock.
    }
  }

  @override
  Future<void> release() async {
    try {
      await _file.delete();
    } on FileSystemException {
      // Already gone.
    }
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
  Future<void> keepAlive() async {}

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    _locks._release(_name);
  }
}

/// The app's locks. Tests override it with in-memory ones.
final appLocksProvider = Provider<AppLocks>((ref) => FileAppLocks());
