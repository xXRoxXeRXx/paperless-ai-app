import '../../../core/background/app_locks.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../upload/data/upload_ids.dart';
import 'watched_folder_sync.dart';

/// An Account's saved upload queue as the place a sync in the background
/// run queues files: each is staged, then added as waiting, as the app
/// does, each with its Watched Folder's own upload Library, or else the
/// Account's ([UploadLibraryStore]).
/// The app shows them once it opens, or at once when it is running
/// ([QueueChangeSignal]).
class StoreUploadQueue implements WatchedUploadQueue {
  StoreUploadQueue({
    required this._accountId,
    required this._queue,
    required this._staging,
    required this._library,
    required this._ids,
    required this._signal,
    required this._now,
    this._guard,
  });

  final String _accountId;

  /// Keeps the files from being staged and queued once the Account is
  /// signed out; none in the app, which never runs signed out.
  final AccountDataGuard? _guard;
  final UploadQueueStore _queue;
  final UploadStagingStore _staging;
  final UploadLibraryStore _library;
  final UploadIds _ids;
  final QueueChangeSignal _signal;
  final DateTime Function() _now;

  @override
  Future<Set<String>> queuedHashes() async => {
    for (final item in await queuedWatchedItemsIn(_queue, _staging))
      ?item.origin?.sha256,
  };

  @override
  Future<void> removeLost(Set<String> sha256s) async {
    final removed = {
      for (final item in await lostWatchedItemsIn(_queue, _staging))
        if (sha256s.contains(item.origin?.sha256)) item.id,
    };
    if (removed.isEmpty) return;
    await guardedMerge(_queue, _guard, removed: removed);
    _signal.notify(_accountId);
  }

  @override
  Future<bool> enqueue(
    List<(UploadFile, UploadOrigin)> files, {
    Map<String, UploadLibrary> libraries = const {},
  }) async {
    final createdAt = _now().millisecondsSinceEpoch;
    final accountLibrary = await _readLibrary();
    // Items without a staged copy, as [queuedHashes] left them out.
    final lost = {
      for (final item in await _queue.read())
        if (item.kind == PersistedUploadKind.waiting ||
            item.kind == PersistedUploadKind.failed)
          ?item.origin?.sha256: item,
    };
    final replaced = <String, PersistedUploadItem>{};
    final added = <PersistedUploadItem>[];
    for (final (file, origin) in files) {
      final old = lost[origin.sha256];
      final id = old?.id ?? _ids.newItemId();
      final StagedUploadFile staged;
      try {
        staged = await _stage(id, file);
      } on AccountSignedOut {
        rethrow;
      } on AppLockUnavailable {
        // The queue cannot be written either, and trying each file would
        // only take long.
        await _deleteStaged(added);
        rethrow;
      } on Object {
        // Unreadable now: not in the upload record, so the next sync
        // tries it again.
        continue;
      }
      if (old != null) replaced[id] = old;
      added.add(
        PersistedUploadItem(
          id: id,
          fileName: file.name,
          kind: PersistedUploadKind.waiting,
          createdAtMs: old?.createdAtMs ?? createdAt,
          stagedPath: staged.path,
          mimeType: staged.mimeType,
          fileLength: staged.length,
          // An earlier attempt may have stored the file.
          idempotencyKey: old?.idempotencyKey ?? _ids.newIdempotencyKey(),
          afterLostAnswer: old?.afterLostAnswer ?? false,
          afterServerError: old?.afterServerError ?? false,
          failedRuns: old?.failedRuns ?? 0,
          origin: origin,
          library: old == null
              ? libraries[origin.folderId] ?? accountLibrary
              : old.library,
        ),
      );
    }
    if (added.isEmpty) return true;
    final List<PersistedUploadItem> queue;
    try {
      queue = await guardedMerge(
        _queue,
        _guard,
        changed: added,
        basedOn: replaced,
      );
    } on Object {
      // No item names the copies: nothing else would delete them. The next
      // sync stages the files again.
      await _deleteStaged(added);
      rethrow;
    }
    // The app removed or changed an item meanwhile: that stays.
    final stagedPaths = {for (final item in queue) item.stagedPath};
    await _deleteStaged([
      for (final item in added)
        if (!stagedPaths.contains(item.stagedPath)) item,
    ]);
    _signal.notify(_accountId);
    return true;
  }

  /// Deletes the staged copies of [items].
  Future<void> _deleteStaged(Iterable<PersistedUploadItem> items) async {
    for (final item in items) {
      try {
        await _staging.delete(item.stagedPath!);
      } on Object {
        // Only takes up space.
      }
    }
  }

  /// The Account's upload Library; an unreadable one is the Instance's
  /// default Library, so the files are still queued.
  Future<UploadLibrary?> _readLibrary() async {
    try {
      return await _library.read();
    } on Object {
      return null;
    }
  }

  Future<StagedUploadFile> _stage(String id, UploadFile file) {
    Future<StagedUploadFile> stage() => _staging.stage(id, file);
    return _guard == null ? stage() : _guard.write(stage);
  }
}
