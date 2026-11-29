import '../../../core/unset.dart';
import '../../../core/upload/pending_upload_store.dart';
import '../data/upload_repository.dart';

/// Where one file of the upload form stands.
enum UploadStage {
  /// Not sent yet: waits for its turn.
  waiting,
  sending,

  /// Stored; its Processing Status is followed until processing ends.
  processing,

  /// Stored; its Processing Status is not followed (no read access, or
  /// the Document is gone).
  stored,
  processed,
  processingFailed,
  processingSkipped,

  /// Stored, but checking its Processing Status failed repeatedly; the
  /// user may check again.
  statusUnknown,
  duplicate,
  rejected,

  /// The request failed or the Instance could not store the file; the
  /// user may send it again.
  failed,

  /// Companion Mode: handed on to Paperless-ngx.
  forwarded;

  /// Something went wrong that the user should notice.
  bool get isProblem =>
      this == failed ||
      this == rejected ||
      this == processingFailed ||
      this == statusUnknown;
}

/// What sends one file to the Instance: the file, the form's choices and
/// the idempotency key that every attempt carries, so a retry never stores
/// it twice.
class UploadRequest {
  const UploadRequest({
    required this.file,
    required this.metadata,
    required this.idempotencyKey,
  });

  final UploadFile file;
  final UploadMetadata metadata;
  final String idempotencyKey;
}

/// One file sent (or being sent) to the Instance, with what happened.
class UploadItem {
  /// Failed checks in a row after which the Processing Status of a file is
  /// no longer polled until the user asks.
  static const maxCheckFailures = 3;

  const UploadItem({
    required this.id,
    required this.fileName,
    this.request,
    this.sending = false,
    this.progress = 0,
    this.result,
    this.error,
    this.tracking = false,
    this.status,
    this.afterLostAnswer = false,
    this.checkFailures = 0,
  });

  /// A Document stored before the app last ended whose processing had not
  /// ended then; followed again from its Processing Status.
  factory UploadItem.restored(int id, PendingUpload pending) => UploadItem(
    id: id,
    fileName: pending.fileName,
    result: UploadStored(pending.documentId),
    tracking: true,
  );

  /// A file of the form to send with [request].
  factory UploadItem.toSend(int id, UploadRequest request) =>
      UploadItem(id: id, fileName: request.file.name, request: request);

  /// Local id, unique while the app runs.
  final int id;
  final String fileName;

  /// What sends the file; null for a Document taken up again after an app
  /// start, which is only followed and never sent.
  final UploadRequest? request;

  /// Being sent right now; [progress] is the share sent, from 0 to 1.
  final bool sending;
  final double progress;

  /// What the Instance answered; null until it did.
  final UploadResult? result;

  /// Why the last attempt failed (an [InstanceError] or other failure);
  /// null when it did not.
  final Object? error;

  /// The Processing Status of a stored Document is being followed
  /// (Built-in Archive with read access).
  final bool tracking;

  /// The Processing Status once it reached an end; null while pending.
  final ProcessingStatus? status;

  /// Sent again after the answer to an earlier attempt was lost: that
  /// attempt may have stored the file already.
  final bool afterLostAnswer;

  /// Checks of the Processing Status that failed in a row.
  final int checkFailures;

  /// The Document the Instance stored this file as; null until it did.
  int? get storedDocumentId => switch (result) {
    UploadStored(:final documentId) => documentId,
    _ => null,
  };

  UploadStage get stage {
    if (sending) return UploadStage.sending;
    if (error != null) return UploadStage.failed;
    return switch (result) {
      null => UploadStage.waiting,
      UploadStored() => switch (status) {
        ProcessingStatus.processed => UploadStage.processed,
        ProcessingStatus.failed => UploadStage.processingFailed,
        ProcessingStatus.skipped => UploadStage.processingSkipped,
        null when !tracking => UploadStage.stored,
        null when checkFailures >= maxCheckFailures =>
          UploadStage.statusUnknown,
        null => UploadStage.processing,
      },
      UploadDuplicate() => UploadStage.duplicate,
      UploadRejected() => UploadStage.rejected,
      UploadFailed() => UploadStage.failed,
      UploadForwarded() => UploadStage.forwarded,
    };
  }

  bool get waiting => stage == UploadStage.waiting;

  /// The file can be sent again, or its status checked again.
  bool get canRetry =>
      stage == UploadStage.failed || stage == UploadStage.statusUnknown;

  /// A stored Document whose Processing Status is being polled.
  bool get processing => stage == UploadStage.processing;

  /// Stored on the Instance and followed, but its processing has not ended:
  /// kept across app starts so it is checked again.
  bool get pendingOnInstance =>
      tracking && status == null && storedDocumentId != null;

  /// Nothing more happens to this file.
  bool get finished => switch (stage) {
    UploadStage.waiting ||
    UploadStage.sending ||
    UploadStage.processing ||
    UploadStage.statusUnknown ||
    UploadStage.failed => false,
    _ => true,
  };

  /// A copy with the given fields changed; [result], [error] and [status]
  /// are cleared by an explicit null.
  UploadItem copyWith({
    bool? sending,
    double? progress,
    Object? result = unset,
    Object? error = unset,
    bool? tracking,
    Object? status = unset,
    bool? afterLostAnswer,
    int? checkFailures,
  }) => UploadItem(
    id: id,
    fileName: fileName,
    request: request,
    sending: sending ?? this.sending,
    progress: progress ?? this.progress,
    result: identical(result, unset) ? this.result : result as UploadResult?,
    error: identical(error, unset) ? this.error : error,
    tracking: tracking ?? this.tracking,
    status: identical(status, unset)
        ? this.status
        : status as ProcessingStatus?,
    afterLostAnswer: afterLostAnswer ?? this.afterLostAnswer,
    checkFailures: checkFailures ?? this.checkFailures,
  );
}

/// The upload form's state: the files chosen but not sent yet ([draft]),
/// their optional [metadata], and the files sent so far ([items]).
class UploadFormState {
  const UploadFormState({
    this.draft = const [],
    this.metadata = const UploadMetadata(),
    this.items = const [],
  });

  final List<UploadFile> draft;
  final UploadMetadata metadata;
  final List<UploadItem> items;

  UploadFormState copyWith({
    List<UploadFile>? draft,
    UploadMetadata? metadata,
    List<UploadItem>? items,
  }) => UploadFormState(
    draft: draft ?? this.draft,
    metadata: metadata ?? this.metadata,
    items: items ?? this.items,
  );
}
