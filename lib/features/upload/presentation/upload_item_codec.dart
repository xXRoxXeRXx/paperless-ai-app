import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../data/upload_repository.dart';
import 'upload_item.dart';

/// [item] as the upload queue stores it across restarts. The staged file
/// is named only while the file may still be sent.
PersistedUploadItem persistUploadItem(UploadItem item) {
  final (stagedRequest, errorMessage, afterLostAnswer) = switch (item.phase) {
    WaitingPhase(:final request, :final afterLostAnswer) ||
    SendingPhase(
      :final request,
      :final afterLostAnswer,
    ) => (request, null, afterLostAnswer),
    SendFailedPhase(:final request, :final reason, :final afterLostAnswer) => (
      request,
      reason,
      afterLostAnswer,
    ),
    RejectedPhase(:final reason) => (null, reason, false),
    _ => (null, null, false),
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
    idempotencyKey: request?.idempotencyKey,
    documentId: switch (item.phase) {
      DuplicatePhase(:final documentId) => documentId,
      _ => item.storedDocumentId,
    },
    taskId: switch (item.phase) {
      ProcessingPhase(:final taskId) => taskId,
      _ => null,
    },
    errorMessage: errorMessage,
    afterLostAnswer: afterLostAnswer,
  );
}

/// The [UploadItem] the upload queue stored as [persisted].
///
/// A file still to send gets a request to send it again only when its
/// staged copy [stagedExists]; without one it has failed for good. A file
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
  final taskId = persisted.taskId;
  final followable = documentId != null || taskId != null;
  final phase = switch (persisted.kind) {
    PersistedUploadKind.waiting ||
    PersistedUploadKind.sending => switch (request()) {
      final request? => WaitingPhase(
        request,
        afterLostAnswer:
            persisted.kind == PersistedUploadKind.sending ||
            persisted.afterLostAnswer,
      ),
      null => const SendFailedPhase(),
    },
    PersistedUploadKind.failed => SendFailedPhase(
      request: request(),
      reason: persisted.errorMessage,
      afterLostAnswer: persisted.afterLostAnswer,
    ),
    PersistedUploadKind.processing when followable => ProcessingPhase(
      documentId,
      taskId: taskId,
    ),
    PersistedUploadKind.statusUnknown when followable => ProcessingPhase(
      documentId,
      taskId: taskId,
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
