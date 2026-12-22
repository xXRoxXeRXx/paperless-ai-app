import '../../../core/background/queue_change_signal.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../upload/presentation/upload_ids.dart';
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
  Future<Set<String>> queuedHashes() async =>
      queuedWatchedHashesIn(await _queue.read());

  @override
  Future<bool> enqueue(
    List<(UploadFile, UploadOrigin)> files, {
    Map<String, UploadLibrary> libraries = const {},
  }) async {
    final createdAt = _now().millisecondsSinceEpoch;
    final accountLibrary = await _readLibrary();
    final added = <PersistedUploadItem>[];
    for (final (file, origin) in files) {
      final id = _ids.newItemId();
      final StagedUploadFile staged;
      try {
        staged = await _stage(id, file);
      } on AccountSignedOut {
        rethrow;
      } on Object {
        // Unreadable now: not in the upload record, so the next sync
        // tries it again.
        continue;
      }
      added.add(
        PersistedUploadItem(
          id: id,
          fileName: file.name,
          kind: PersistedUploadKind.waiting,
          createdAtMs: createdAt,
          stagedPath: staged.path,
          mimeType: staged.mimeType,
          fileLength: staged.length,
          idempotencyKey: _ids.newIdempotencyKey(),
          origin: origin,
          library: libraries[origin.folderId] ?? accountLibrary,
        ),
      );
    }
    if (added.isEmpty) return true;
    await guardedMerge(_queue, _guard, changed: added);
    _signal.notify(_accountId);
    return true;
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
