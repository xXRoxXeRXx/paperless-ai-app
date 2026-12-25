import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import 'upload_item.dart';
import 'upload_repository.dart';

/// [item] as the upload queue stores it across restarts. The staged file
/// is named only while the file may still be sent; the idempotency key of a
/// failed file is kept without one too.
PersistedUploadItem persistUploadItem(UploadItem item) {
  final (
    stagedRequest,
    errorMessage,
    afterLostAnswer,
    afterServerError,
  ) = switch (item.phase) {
    WaitingPhase(
      :final request,
      :final afterLostAnswer,
      :final afterServerError,
    ) ||
    SendingPhase(
      :final request,
      :final afterLostAnswer,
      :final afterServerError,
    ) => (request, null, afterLostAnswer, afterServerError),
    SendFailedPhase(
      :final request,
      :final reason,
      :final afterLostAnswer,
      :final afterServerError,
    ) =>
      (request, reason, afterLostAnswer, afterServerError),
    RejectedPhase(:final reason) => (null, reason, false, false),
    _ => (null, null, false, false),
  };
  final request = stagedRequest?.stagedPath == null ? null : stagedRequest;
  return PersistedUploadItem(
    id: item.id,
    fileName: item.fileName,
    kind: _kinds[item.stage]!,
    createdAtMs: item.createdAt.millisecondsSinceEpoch,
    stagedPath: request?.stagedPath,
    mimeType: request?.file.mimeType,
    fileLength: request?.file.length,
    idempotencyKey: switch (item.phase) {
      SendFailedPhase(:final idempotencyKey) => idempotencyKey,
      _ => request?.idempotencyKey,
    },
    documentId: switch (item.phase) {
      DuplicatePhase(:final documentId) => documentId,
      _ => item.storedDocumentId,
    },
    taskId: switch (item.phase) {
      ProcessingPhase(target: TaskTarget(:final taskId)) => taskId,
      _ => null,
    },
    errorMessage: errorMessage,
    afterLostAnswer: afterLostAnswer,
    afterServerError: afterServerError,
    origin: item.origin,
    failedRuns: item.failedRuns,
    library: item.library,
    sentToDefaultLibrary: item.sentToDefaultLibrary,
  );
}

/// The [UploadItem] the upload queue stored as [persisted].
///
/// A file still to send gets a request to send it again only when its
/// staged copy [stagedExists]; without one it has failed, and only a sync of
/// its Watched Folder can stage it again. A file
/// interrupted while sending waits to be sent again, knowing the answer
/// may have been lost.
UploadItem restoreUploadItem(
  PersistedUploadItem persisted, {
  required UploadStagingStore staging,
  required bool stagedExists,
}) {
  UploadRequest? request() {
    final path = persisted.stagedPath;
    final key = persisted.idempotencyKey;
    if (!stagedExists || path == null || key == null) return null;
    final staged = StagedUploadFile(
      path: path,
      name: persisted.fileName,
      mimeType: persisted.mimeType ?? UploadFile.typeOf(persisted.fileName),
      length: persisted.fileLength ?? 0,
    );
    return UploadRequest(
      file: staging.openStaged(staged),
      idempotencyKey: key,
      stagedPath: path,
    );
  }

  final documentId = persisted.documentId;
  // Stored as `taskId` or `documentId`, the shape kept since before
  // ProcessingTarget; a task wins, as its Document is only known once it
  // ended.
  final target = switch ((persisted.taskId, documentId)) {
    (final String taskId, _) => TaskTarget(taskId),
    (null, final int id) => DocumentTarget(id),
    _ => null,
  };
  final phase = switch (persisted.kind) {
    PersistedUploadKind.waiting ||
    PersistedUploadKind.sending => switch (request()) {
      final request? => WaitingPhase(
        request,
        afterLostAnswer:
            persisted.kind == PersistedUploadKind.sending ||
            persisted.afterLostAnswer,
        afterServerError: persisted.afterServerError,
      ),
      null => SendFailedPhase(
        keptKey: persisted.idempotencyKey,
        afterLostAnswer:
            persisted.kind == PersistedUploadKind.sending ||
            persisted.afterLostAnswer,
        afterServerError: persisted.afterServerError,
      ),
    },
    PersistedUploadKind.failed => SendFailedPhase(
      request: request(),
      keptKey: persisted.idempotencyKey,
      reason: persisted.errorMessage,
      afterLostAnswer: persisted.afterLostAnswer,
      afterServerError: persisted.afterServerError,
    ),
    PersistedUploadKind.processing when target != null => ProcessingPhase(
      target,
    ),
    PersistedUploadKind.statusUnknown when target != null => ProcessingPhase(
      target,
      checkFailures: UploadItem.maxCheckFailures,
    ),
    PersistedUploadKind.stored when documentId != null => StoredPhase(
      documentId,
    ),
    // A Paperless-ngx task may end without naming its Document.
    PersistedUploadKind.processed => StoredPhase(
      documentId,
      status: ProcessingStatus.processed,
    ),
    PersistedUploadKind.processingFailed => StoredPhase(
      documentId,
      status: ProcessingStatus.failed,
    ),
    PersistedUploadKind.processingSkipped => StoredPhase(
      documentId,
      status: ProcessingStatus.skipped,
    ),
    PersistedUploadKind.duplicate => DuplicatePhase(documentId),
    PersistedUploadKind.rejected => RejectedPhase(persisted.errorMessage),
    PersistedUploadKind.forwarded => const ForwardedPhase(),
    // Stored without its Document: nothing left to follow or send.
    _ => SendFailedPhase(reason: persisted.errorMessage),
  };
  return UploadItem(
    id: persisted.id,
    fileName: persisted.fileName,
    createdAt: DateTime.fromMillisecondsSinceEpoch(persisted.createdAtMs),
    phase: phase,
    origin: persisted.origin,
    failedRuns: persisted.failedRuns,
    library: persisted.library,
    sentToDefaultLibrary: persisted.sentToDefaultLibrary,
  );
}

const _kinds = {
  UploadStage.waiting: PersistedUploadKind.waiting,
  UploadStage.sending: PersistedUploadKind.sending,
  UploadStage.processing: PersistedUploadKind.processing,
  UploadStage.stored: PersistedUploadKind.stored,
  UploadStage.processed: PersistedUploadKind.processed,
  UploadStage.processingFailed: PersistedUploadKind.processingFailed,
  UploadStage.processingSkipped: PersistedUploadKind.processingSkipped,
  UploadStage.statusUnknown: PersistedUploadKind.statusUnknown,
  UploadStage.duplicate: PersistedUploadKind.duplicate,
  UploadStage.rejected: PersistedUploadKind.rejected,
  UploadStage.failed: PersistedUploadKind.failed,
  UploadStage.forwarded: PersistedUploadKind.forwarded,
};
