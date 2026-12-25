import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../background/app_locks.dart';
import '../credentials/account.dart';
import 'upload_queue_store.dart';
import 'watched_folder_store.dart';

/// The lock held while one Account's data on the device is written by the
/// background run or an `AccountWork`, or deleted on sign-out (see
/// [AccountDataGuard]).
///
/// Held in the locks shared with the background run for the data that run
/// writes (upload queue, staged files, Watched Folders), and in
/// [appDataLocksProvider] for what only the app writes.
String accountDataLock(String accountId) =>
    accountScoped('account-data', accountId);

/// The locks for the data only the app itself writes: chats, pinned
/// Documents, cached files and so on. They hold within the app only, so
/// neither the user nor a sign-out waits for a background run that stages a
/// large file or was killed, and they need no file on a full device.
final appDataLocksProvider = Provider<AppLocks>((ref) => InProcessAppLocks());

/// A write of the background run found its Account signed out: nothing
/// was written.
class AccountSignedOut implements Exception {
  const AccountSignedOut();

  @override
  String toString() => 'AccountSignedOut';
}

/// Keeps the background run, and work of the app that outlasts its Account
/// (`AccountWork`), from writing an Account's data back once the user signed
/// out of it.
///
/// The run reads the Account's data and credentials once, at its start,
/// and may still be at work when the user signs out. Sign-out first takes
/// the Account off the device's Accounts, then deletes its data while
/// holding [accountDataLock]. Each guarded write holds that lock
/// too, and first checks that the Account is still signed in: a write
/// after sign-out throws [AccountSignedOut] instead of writing.
class AccountDataGuard {
  AccountDataGuard({
    required this.accountId,
    required this._locks,
    required this._signedIn,
  });

  final String accountId;
  final AppLocks _locks;
  final Future<bool> Function() _signedIn;

  /// Runs [write] while the Account is signed in; throws
  /// [AccountSignedOut] otherwise.
  Future<T> write<T>(Future<T> Function() write) =>
      _locks.hold(accountDataLock(accountId), () async {
        if (!await _signedIn()) throw const AccountSignedOut();
        return write();
      });
}

/// A [WatchedFolderStore] whose updates go through an [AccountDataGuard].
class GuardedWatchedFolderStore implements WatchedFolderStore {
  GuardedWatchedFolderStore(this._store, this._guard);

  final WatchedFolderStore _store;
  final AccountDataGuard _guard;

  @override
  Future<WatchedFolderState> read() => _store.read();

  @override
  Future<WatchedFolderState> update(
    WatchedFolderState Function(WatchedFolderState state) change,
  ) => _guard.write(() => _store.update(change));

  @override
  Future<void> clear() => _store.clear();
}

/// Merges into an [UploadQueueStore] through an [AccountDataGuard]; null
/// guards nothing.
Future<List<PersistedUploadItem>> guardedMerge(
  UploadQueueStore queue,
  AccountDataGuard? guard, {
  Iterable<PersistedUploadItem> changed = const [],
  Set<String> removed = const {},
  bool onlyStored = false,
  Map<String, PersistedUploadItem> basedOn = const {},
}) {
  Future<List<PersistedUploadItem>> merge() => queue.merge(
    changed: changed,
    removed: removed,
    onlyStored: onlyStored,
    basedOn: basedOn,
  );
  return guard == null ? merge() : guard.write(merge);
}
