import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import 'upload_ids.dart';
import 'upload_item.dart';

/// What a file entering the upload queue starts with: the same for the app
/// and the background run.
///
/// A new file gets its own id and idempotency key and the current upload
/// Library. One staged again in the place of its [UploadItem] that lost its
/// staged copy keeps what that item had: an earlier attempt may have stored
/// the file, so it must be sent as the same upload, to the same Library.
class QueuedUpload {
  QueuedUpload({
    required this._old,
    required this._fileName,
    required this._origin,
    required DateTime now,
    required UploadLibrary? newLibrary,
    required UploadIds ids,
  }) : id = _old?.id ?? ids.newItemId(),
       _createdAt = _old?.createdAt ?? now,
       _newKey = ids.newIdempotencyKey(),
       // The old item's null is a choice too: the default Library.
       _library = _old == null ? newLibrary : _old.library;

  final UploadItem? _old;

  /// The item's id, also the one to stage the file under.
  final String id;
  final String _fileName;
  final UploadOrigin? _origin;
  final DateTime _createdAt;
  final String _newKey;
  final UploadLibrary? _library;

  SendFailedPhase? get _oldPhase => switch (_old?.phase) {
    final SendFailedPhase phase => phase,
    _ => null,
  };

  /// The item once the file is [staged] in [staging]: it waits to be sent.
  UploadItem waiting(StagedUploadFile staged, UploadStagingStore staging) =>
      _item(
        WaitingPhase(
          UploadRequest(
            file: staging.openStaged(staged),
            idempotencyKey: _oldPhase?.idempotencyKey ?? _newKey,
            stagedPath: staged.path,
          ),
          afterLostAnswer: _oldPhase?.afterLostAnswer ?? false,
          afterServerError: _oldPhase?.afterServerError ?? false,
        ),
      );

  /// The item when staging the file failed with [error]. A new file has no
  /// idempotency key then, as it was never staged.
  UploadItem notStaged(Object error) => _item(
    SendFailedPhase(
      keptKey: _oldPhase?.idempotencyKey,
      error: error,
      afterLostAnswer: _oldPhase?.afterLostAnswer ?? false,
      afterServerError: _oldPhase?.afterServerError ?? false,
    ),
  );

  UploadItem _item(UploadPhase phase) => UploadItem(
    id: id,
    fileName: _fileName,
    createdAt: _createdAt,
    origin: _origin,
    failedRuns: _old?.failedRuns ?? 0,
    library: _library,
    phase: phase,
  );
}
