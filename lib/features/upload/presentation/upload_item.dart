import '../../../core/unset.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../data/upload_repository.dart';

/// Where one file in the upload queue stands.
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

  /// Actively uploading or being processed on the Instance.
  bool get isActive => this == waiting || this == sending || this == processing;

  /// Something went wrong that the user should notice.
  bool get isProblem =>
      this == failed ||
      this == rejected ||
      this == processingFailed ||
      this == statusUnknown;

  /// Counted in the Navigation Rail badge and menu-button status dot.
  bool get countsInBadge => isActive || isProblem;
}

/// What sends one file to the Instance: the staged file and the idempotency
/// key that every attempt carries, so a retry never stores it twice.
class UploadRequest {
  const UploadRequest({
    required this.file,
    required this.idempotencyKey,
    this.stagedPath,
  });

  final UploadFile file;
  final String idempotencyKey;

  /// Path inside [UploadStagingStore], when the file was staged on disk.
  final String? stagedPath;
}

/// One file queued, uploading, processing, or completed in the upload queue.
class UploadItem {
  /// Failed checks in a row after which the Processing Status of a file is
  /// no longer polled until the user asks.
  static const maxCheckFailures = 3;

  const UploadItem({
    required this.id,
    required this.fileName,
    required this.createdAt,
    this.request,
    this.sending = false,
    this.progress = 0,
    this.result,
    this.error,
    this.persistedFailed = false,
    this.persistedError,
    this.tracking = false,
    this.status,
    this.afterLostAnswer = false,
    this.checkFailures = 0,
  });

  /// A file queued to send with [request].
  factory UploadItem.toSend({
    required String id,
    required UploadRequest request,
    required DateTime createdAt,
  }) => UploadItem(
    id: id,
    fileName: request.file.name,
    createdAt: createdAt,
    request: request,
  );

  /// Stable local id, preserved across restarts.
  final String id;
  final String fileName;
  final DateTime createdAt;

  /// What sends the file; null once the file was accepted/rejected/duplicated
  /// or restored without a staged file.
  final UploadRequest? request;

  /// Being sent right now; [progress] is the share sent, from 0 to 1.
  final bool sending;
  final double progress;

  /// What the Instance answered; null until it did.
  final UploadResult? result;

  /// Why the last attempt failed (an [InstanceError] or other failure);
  /// null when it did not.
  final Object? error;

  /// True when restored from persistence in a failed state without an
  /// in-memory [error] exception object.
  final bool persistedFailed;

  /// Optional error text restored from persistence.
  final String? persistedError;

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

  /// The Document that can be opened from this row, if any.
  int? get openableDocumentId => switch (result) {
    UploadStored(:final documentId)
        when stage == UploadStage.processed ||
            stage == UploadStage.stored ||
            stage == UploadStage.processingSkipped =>
      documentId,
    UploadDuplicate(:final documentId) => documentId,
    _ => null,
  };

  UploadStage get stage {
    if (sending) return UploadStage.sending;
    if (error != null || persistedFailed) return UploadStage.failed;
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

  /// Can be cancelled while waiting or actively uploading.
  bool get canCancel =>
      stage == UploadStage.waiting || stage == UploadStage.sending;

  /// The file can be sent again, or its status checked again.
  bool get canRetry =>
      (stage == UploadStage.failed && request != null) ||
      stage == UploadStage.statusUnknown;

  /// Can be removed from the list by the user.
  bool get canRemove => !canCancel && stage != UploadStage.processing;

  /// A stored Document whose Processing Status is being polled.
  bool get processing => stage == UploadStage.processing;

  /// Belongs to the completed history section (not active, not a problem).
  bool get isCompleted => !stage.countsInBadge;

  /// Converts this item into a serializable [PersistedUploadItem].
  PersistedUploadItem toPersisted() {
    final stagedPath = request?.stagedPath;
    final hasFile =
        stagedPath != null &&
        (stage == UploadStage.waiting ||
            stage == UploadStage.sending ||
            stage == UploadStage.failed);
    final errorMsg = switch (result) {
      UploadRejected(:final reason) => reason,
      UploadFailed(:final reason) => reason,
      _ => persistedError,
    };
    final docId = switch (result) {
      UploadStored(:final documentId) => documentId,
      UploadDuplicate(:final documentId) => documentId,
      _ => null,
    };
    return PersistedUploadItem(
      id: id,
      fileName: fileName,
      kind: _persistedKind(stage),
      createdAtMs: createdAt.millisecondsSinceEpoch,
      stagedPath: hasFile ? stagedPath : null,
      mimeType: hasFile ? request?.file.mimeType : null,
      fileLength: hasFile ? request?.file.length : null,
      idempotencyKey: hasFile ? request?.idempotencyKey : null,
      documentId: docId,
      errorMessage: errorMsg,
      afterLostAnswer: afterLostAnswer,
    );
  }

  static PersistedUploadKind _persistedKind(UploadStage stage) =>
      switch (stage) {
        UploadStage.waiting => PersistedUploadKind.waiting,
        UploadStage.sending => PersistedUploadKind.sending,
        UploadStage.processing => PersistedUploadKind.processing,
        UploadStage.stored => PersistedUploadKind.stored,
        UploadStage.processed => PersistedUploadKind.processed,
        UploadStage.processingFailed => PersistedUploadKind.processingFailed,
        UploadStage.processingSkipped => PersistedUploadKind.processingSkipped,
        UploadStage.statusUnknown => PersistedUploadKind.statusUnknown,
        UploadStage.duplicate => PersistedUploadKind.duplicate,
        UploadStage.rejected => PersistedUploadKind.rejected,
        UploadStage.failed => PersistedUploadKind.failed,
        UploadStage.forwarded => PersistedUploadKind.forwarded,
      };

  /// Restores an [UploadItem] from persistence.
  ///
  /// When [stagedExists] is true for `waiting`/`sending`/`failed` items, a
  /// runnable [UploadRequest] is attached; an interrupted `sending` item
  /// resumes as `waiting` with `afterLostAnswer = true`.
  static UploadItem fromPersisted(
    PersistedUploadItem persisted, {
    required UploadStagingStore staging,
    required bool stagedExists,
  }) {
    final createdAt = DateTime.fromMillisecondsSinceEpoch(
      persisted.createdAtMs,
    );
    UploadRequest? buildRequest() {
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

    return switch (persisted.kind) {
      PersistedUploadKind.waiting || PersistedUploadKind.sending => () {
        final req = buildRequest();
        if (req == null) {
          return UploadItem(
            id: persisted.id,
            fileName: persisted.fileName,
            createdAt: createdAt,
            persistedFailed: true,
          );
        }
        return UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          request: req,
          // Interrupted mid-flight: resume with the same idempotency key and
          // treat a duplicate reply as stored.
          afterLostAnswer:
              persisted.kind == PersistedUploadKind.sending ||
              persisted.afterLostAnswer,
        );
      }(),
      PersistedUploadKind.failed => () {
        final req = buildRequest();
        return UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          request: req,
          result: persisted.errorMessage != null
              ? UploadFailed(persisted.errorMessage)
              : null,
          persistedFailed: persisted.errorMessage == null,
          persistedError: persisted.errorMessage,
          afterLostAnswer: persisted.afterLostAnswer,
        );
      }(),
      PersistedUploadKind.processing when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
          tracking: true,
        ),
      PersistedUploadKind.statusUnknown when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
          tracking: true,
          checkFailures: maxCheckFailures,
        ),
      PersistedUploadKind.stored when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
        ),
      PersistedUploadKind.processed when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
          status: ProcessingStatus.processed,
        ),
      PersistedUploadKind.processingFailed when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
          status: ProcessingStatus.failed,
        ),
      PersistedUploadKind.processingSkipped when persisted.documentId != null =>
        UploadItem(
          id: persisted.id,
          fileName: persisted.fileName,
          createdAt: createdAt,
          result: UploadStored(persisted.documentId!),
          status: ProcessingStatus.skipped,
        ),
      PersistedUploadKind.duplicate => UploadItem(
        id: persisted.id,
        fileName: persisted.fileName,
        createdAt: createdAt,
        result: UploadDuplicate(persisted.documentId),
      ),
      PersistedUploadKind.rejected => UploadItem(
        id: persisted.id,
        fileName: persisted.fileName,
        createdAt: createdAt,
        result: UploadRejected(persisted.errorMessage),
      ),
      PersistedUploadKind.forwarded => UploadItem(
        id: persisted.id,
        fileName: persisted.fileName,
        createdAt: createdAt,
        result: const UploadForwarded(),
      ),
      _ => UploadItem(
        id: persisted.id,
        fileName: persisted.fileName,
        createdAt: createdAt,
        persistedFailed: true,
        persistedError: persisted.errorMessage,
      ),
    };
  }

  /// A copy with the given fields changed; nullable fields are cleared by an
  /// explicit null.
  UploadItem copyWith({
    Object? request = unset,
    bool? sending,
    double? progress,
    Object? result = unset,
    Object? error = unset,
    bool? persistedFailed,
    Object? persistedError = unset,
    bool? tracking,
    Object? status = unset,
    bool? afterLostAnswer,
    int? checkFailures,
  }) => UploadItem(
    id: id,
    fileName: fileName,
    createdAt: createdAt,
    request: identical(request, unset)
        ? this.request
        : request as UploadRequest?,
    sending: sending ?? this.sending,
    progress: progress ?? this.progress,
    result: identical(result, unset) ? this.result : result as UploadResult?,
    error: identical(error, unset) ? this.error : error,
    persistedFailed: persistedFailed ?? this.persistedFailed,
    persistedError: identical(persistedError, unset)
        ? this.persistedError
        : persistedError as String?,
    tracking: tracking ?? this.tracking,
    status: identical(status, unset)
        ? this.status
        : status as ProcessingStatus?,
    afterLostAnswer: afterLostAnswer ?? this.afterLostAnswer,
    checkFailures: checkFailures ?? this.checkFailures,
  );
}

/// State of the persistent upload queue and lightweight completed history.
class UploadQueueState {
  const UploadQueueState({this.items = const []});

  final List<UploadItem> items;

  /// Number of open/active and problematic items shown in the Navigation Rail
  /// badge and menu-button status dot.
  int get badgeCount => items.where((i) => i.stage.countsInBadge).length;

  /// True when any item is in a problem state (gives error color priority).
  bool get hasError => items.any((i) => i.stage.isProblem);

  /// Active and problem items shown in the top section of the Uploads screen.
  List<UploadItem> get activeOrProblemItems {
    final list = [
      for (final item in items)
        if (item.stage.countsInBadge) item,
    ];
    list.sort((a, b) {
      final order = _activeSortRank(a.stage)
          .compareTo(_activeSortRank(b.stage));
      if (order != 0) return order;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  /// Completed items shown in the bottom section, newest first.
  List<UploadItem> get completedItems {
    final list = [
      for (final item in items)
        if (item.isCompleted) item,
    ];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Number of failed items that can be retried.
  int get retryableFailedCount => items.where((i) => i.canRetry).length;

  bool get hasCompleted => items.any((i) => i.isCompleted);

  static int _activeSortRank(UploadStage stage) => switch (stage) {
    UploadStage.failed ||
    UploadStage.rejected ||
    UploadStage.processingFailed ||
    UploadStage.statusUnknown => 0,
    UploadStage.sending => 1,
    UploadStage.waiting => 2,
    UploadStage.processing => 3,
    _ => 4,
  };

  UploadQueueState copyWith({List<UploadItem>? items}) =>
      UploadQueueState(items: items ?? this.items);
}
