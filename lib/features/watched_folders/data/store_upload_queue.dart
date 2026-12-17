import '../../../core/background/queue_change_signal.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../upload/presentation/upload_ids.dart';
import 'watched_folder_sync.dart';

/// An Account's saved upload queue as the place a sync in the background
/// run queues files: each is staged, then added as waiting, as the app
/// does. The app shows them once it opens, or at once when it is running
/// ([QueueChangeSignal]).
class StoreUploadQueue implements WatchedUploadQueue {
  StoreUploadQueue({
    required this._accountId,
    required this._queue,
    required this._staging,
    required this._ids,
    required this._signal,
    required this._now,
  });

  final String _accountId;
  final UploadQueueStore _queue;
  final UploadStagingStore _staging;
  final UploadIds _ids;
  final QueueChangeSignal _signal;
  final DateTime Function() _now;

  static const _notOnInstance = {
    PersistedUploadKind.waiting,
    PersistedUploadKind.sending,
    PersistedUploadKind.failed,
    PersistedUploadKind.rejected,
  };

  @override
  Future<Set<String>> queuedHashes() async => {
    for (final item in await _queue.read())
      if (item.origin case final origin?
          when _notOnInstance.contains(item.kind))
        origin.sha256,
  };

  @override
  Future<void> enqueue(List<(UploadFile, UploadOrigin)> files) async {
    final createdAt = _now().millisecondsSinceEpoch;
    final added = <PersistedUploadItem>[];
    for (final (file, origin) in files) {
      final id = _ids.newItemId();
      final StagedUploadFile staged;
      try {
        staged = await _staging.stage(id, file);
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
        ),
      );
    }
    if (added.isEmpty) return;
    await _queue.merge(changed: added);
    _signal.notify(_accountId);
  }
}
