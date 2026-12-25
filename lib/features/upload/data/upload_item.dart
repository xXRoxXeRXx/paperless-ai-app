import '../../../core/instance/instance_error.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import 'upload_repository.dart';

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

  /// Handed on to Paperless-ngx (Companion Mode, or a Paperless-ngx
  /// Instance), which processes it on its own.
  forwarded;

  /// Not on the Instance yet, and on its way there: waiting for its turn
  /// or being sent. A failed file waits for "Try again" instead.
  bool get isUnsent => this == waiting || this == sending;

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

/// Where one file in the upload queue stands, with what only that phase
/// knows.
sealed class UploadPhase {
  const UploadPhase();
}

/// Not sent yet: waits for its turn.
final class WaitingPhase extends UploadPhase {
  const WaitingPhase(
    this.request, {
    this.afterLostAnswer = false,
    this.afterServerError = false,
  });

  final UploadRequest request;

  /// The answer to an earlier attempt was lost: that attempt may have
  /// stored the file already, so a duplicate answer means stored.
  final bool afterLostAnswer;

  /// An earlier attempt was answered with a 5xx. A reverse proxy gives one
  /// (502, 504) also after the Instance took the file, so the file is looked
  /// for before it is sent again. Unlike [afterLostAnswer], a duplicate
  /// answer stays a duplicate: mostly nothing was stored, and the Document
  /// found may be an older one.
  final bool afterServerError;
}

/// Being sent right now.
final class SendingPhase extends UploadPhase {
  const SendingPhase(
    this.request, {
    this.progress = 0,
    this.afterLostAnswer = false,
    this.afterServerError = false,
  });

  final UploadRequest request;

  /// The share sent, from 0 to 1.
  final double progress;

  /// See [WaitingPhase.afterLostAnswer].
  final bool afterLostAnswer;

  /// See [WaitingPhase.afterServerError].
  final bool afterServerError;
}

/// The request failed, the Instance could not store the file, or it could
/// not be staged.
final class SendFailedPhase extends UploadPhase {
  const SendFailedPhase({
    this.request,
    this._keptKey,
    this.error,
    this.reason,
    this.afterLostAnswer = false,
    this.afterServerError = false,
  });

  /// What sends the file again; null when it cannot be sent again: it could
  /// not be staged, or its staged copy is gone. The next sync stages a file
  /// from a Watched Folder again.
  final UploadRequest? request;

  final String? _keptKey;

  /// The idempotency key of the earlier attempts, also when there is no
  /// [request] any more: a file staged again is sent with it, so the
  /// Instance knows it from an attempt that may have stored it. Null when
  /// the file was never staged.
  String? get idempotencyKey => request?.idempotencyKey ?? _keptKey;

  /// Why the attempt failed (an [InstanceError] or other failure); not
  /// kept across restarts.
  final Object? error;

  /// Why the Instance could not store the file, when it said.
  final String? reason;

  /// The failed attempt, or one before it, got no answer. See
  /// [WaitingPhase.afterLostAnswer].
  final bool afterLostAnswer;

  /// The failed attempt, or one before it, was answered with a 5xx. See
  /// [WaitingPhase.afterServerError].
  final bool afterServerError;
}

/// Stored as a Document, or being consumed by a Paperless-ngx task: the
/// Processing Status of its [target] is followed until processing ends
/// (Built-in Archive with read access, or Paperless-ngx with the
/// permission to view tasks).
final class ProcessingPhase extends UploadPhase {
  const ProcessingPhase(this.target, {this.checkFailures = 0});

  /// What the Processing Status is read from.
  final ProcessingTarget target;

  /// The Document it was stored as; null while a Paperless-ngx task has
  /// not named its Document yet.
  int? get documentId => switch (target) {
    DocumentTarget(:final documentId) => documentId,
    TaskTarget() => null,
  };

  /// Checks of the Processing Status that failed in a row. From
  /// [UploadItem.maxCheckFailures] on, it is no longer checked until the
  /// user asks.
  final int checkFailures;

  bool get statusUnknown => checkFailures >= UploadItem.maxCheckFailures;
}

/// Stored as [documentId], and no longer followed.
final class StoredPhase extends UploadPhase {
  const StoredPhase(this.documentId, {this.status});

  /// Null when a Paperless-ngx task ended without naming its Document,
  /// such as a failed one.
  final int? documentId;

  /// The Processing Status processing ended with; null when it was not
  /// followed (no read access, or the Document is gone).
  final ProcessingStatus? status;
}

/// The Instance already holds this file.
final class DuplicatePhase extends UploadPhase {
  const DuplicatePhase(this.documentId);

  /// The Document that holds it, when the Instance named it.
  final int? documentId;
}

/// The Instance does not accept the file.
final class RejectedPhase extends UploadPhase {
  const RejectedPhase(this.reason);

  final String? reason;
}

/// Companion Mode: handed on to Paperless-ngx.
final class ForwardedPhase extends UploadPhase {
  const ForwardedPhase();
}

/// The phase a file sent with [request] is in after the Instance answered
/// [result]: the same for the app and the background run. [canTrack] says
/// whether the Account's Processing Status can be followed.
UploadPhase phaseAfterUpload(
  UploadResult result,
  UploadRequest request, {
  required bool afterLostAnswer,
  required bool afterServerError,
  required bool canTrack,
}) {
  // The lost attempt stored the file: the Instance names it as a duplicate
  // of itself. Followed like any stored file.
  if (afterLostAnswer) {
    if (result case UploadDuplicate(:final documentId?)) {
      result = UploadStored(documentId);
    }
  }
  return switch (result) {
    UploadStored(:final target) when canTrack => ProcessingPhase(target),
    UploadStored(:final documentId) => StoredPhase(documentId),
    UploadDuplicate(:final documentId) => DuplicatePhase(documentId),
    UploadRejected(:final reason) => RejectedPhase(reason),
    UploadFailed(:final reason) => SendFailedPhase(
      request: request,
      reason: reason,
      afterLostAnswer: afterLostAnswer,
      afterServerError: afterServerError,
    ),
    UploadForwarded(:final target?) when canTrack => ProcessingPhase(target),
    UploadForwarded() => const ForwardedPhase(),
  };
}

/// The attempt that failed with [error] got no answer, so it may have
/// stored the file. An answer (any HTTP status) means it did not, except
/// for a 5xx, which [WaitingPhase.afterServerError] covers.
bool answerMayBeLost(Object? error) => switch (error) {
  null => false,
  UnreachableError() || TimeoutError() => true,
  InstanceError() => false,
  _ => true,
};

/// One file queued, uploading, processing, or completed in the upload queue.
class UploadItem {
  /// Failed checks in a row after which the Processing Status of a file is
  /// no longer polled until the user asks.
  static const maxCheckFailures = 3;

  const UploadItem({
    required this.id,
    required this.fileName,
    required this.createdAt,
    required this.phase,
    this.origin,
    this.failedRuns = 0,
    this.library,
    this.sentToDefaultLibrary = false,
  });

  /// Failed background runs in a row after which the user is told that a
  /// file from a Watched Folder keeps failing; the runs go on trying.
  static const failedRunsToNotify = 3;

  /// Stable local id, preserved across restarts.
  final String id;
  final String fileName;
  final DateTime createdAt;
  final UploadPhase phase;

  /// The Watched Folder the file came from; null for a file the user
  /// chose.
  final UploadOrigin? origin;

  /// Background runs in a row in which this file from a Watched Folder
  /// could not be sent: the network dropped, the Instance answered with an
  /// error, or it could not be reached. 0 for any other file.
  final int failedRuns;

  /// The upload Library chosen when the file entered the queue, so that a
  /// retry goes to the same place; null for the Instance's default
  /// Library.
  final UploadLibrary? library;

  /// The [library] was no longer available when the file was sent, so it
  /// went to the Instance's default Library.
  final bool sentToDefaultLibrary;

  /// This item in [phase], with [failedRuns] and [sentToDefaultLibrary]
  /// when given.
  UploadItem withPhase(
    UploadPhase phase, {
    int? failedRuns,
    bool? sentToDefaultLibrary,
  }) => UploadItem(
    id: id,
    fileName: fileName,
    createdAt: createdAt,
    phase: phase,
    origin: origin,
    failedRuns: failedRuns ?? this.failedRuns,
    library: library,
    sentToDefaultLibrary: sentToDefaultLibrary ?? this.sentToDefaultLibrary,
  );

  /// What a background run sends now: a file waiting, or one from a
  /// Watched Folder that failed and still has its staged copy. Null when
  /// there is nothing to send.
  ({UploadRequest request, bool afterLostAnswer, bool afterServerError})?
  get toSend => switch (phase) {
    WaitingPhase(
      :final request,
      :final afterLostAnswer,
      :final afterServerError,
    ) =>
      (
        request: request,
        afterLostAnswer: afterLostAnswer,
        afterServerError: afterServerError,
      ),
    SendFailedPhase(
      :final request?,
      :final afterLostAnswer,
      :final afterServerError,
    )
        when origin != null =>
      (
        request: request,
        afterLostAnswer: afterLostAnswer,
        afterServerError: afterServerError,
      ),
    _ => null,
  };

  /// Whether the Instance holds the file: stored, handed on, or already
  /// there. Its hash then enters the upload record of a Watched Folder.
  bool get reachedInstance => switch (phase) {
    ProcessingPhase() ||
    StoredPhase() ||
    DuplicatePhase() ||
    ForwardedPhase() => true,
    _ => false,
  };

  /// Whether a file from a Watched Folder is done with for good: the
  /// Instance holds it ([reachedInstance]) or rejected it, for example its
  /// type. Its hash then enters the upload record, so it is never queued
  /// again.
  bool get settled => reachedInstance || phase is RejectedPhase;

  /// What sends the file; null once the Instance kept or refused it, or
  /// when it cannot be sent again.
  UploadRequest? get request => switch (phase) {
    WaitingPhase(:final request) || SendingPhase(:final request) => request,
    SendFailedPhase(:final request) => request,
    _ => null,
  };

  /// The Document the Instance stored this file as; null until it did.
  int? get storedDocumentId => switch (phase) {
    ProcessingPhase(:final documentId) ||
    StoredPhase(:final documentId) => documentId,
    _ => null,
  };

  /// The Document that can be opened from this row, if any.
  int? get openableDocumentId => switch (phase) {
    StoredPhase(:final documentId, :final status)
        when status != ProcessingStatus.failed =>
      documentId,
    DuplicatePhase(:final documentId) => documentId,
    _ => null,
  };

  UploadStage get stage => switch (phase) {
    WaitingPhase() => UploadStage.waiting,
    SendingPhase() => UploadStage.sending,
    SendFailedPhase() => UploadStage.failed,
    ProcessingPhase(statusUnknown: true) => UploadStage.statusUnknown,
    ProcessingPhase() => UploadStage.processing,
    StoredPhase(:final status) => switch (status) {
      null => UploadStage.stored,
      ProcessingStatus.processed => UploadStage.processed,
      ProcessingStatus.failed => UploadStage.processingFailed,
      ProcessingStatus.skipped => UploadStage.processingSkipped,
    },
    DuplicatePhase() => UploadStage.duplicate,
    RejectedPhase() => UploadStage.rejected,
    ForwardedPhase() => UploadStage.forwarded,
  };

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
}

/// State of the persistent upload queue and lightweight completed history.
class UploadQueueState {
  const UploadQueueState({
    this.items = const [],
    this.heldForUnmetered = const {},
  });

  final List<UploadItem> items;

  /// The ids of the waiting files held back until the network is unmetered,
  /// as last checked: their Watched Folder uploads on Wi-Fi only.
  final Set<String> heldForUnmetered;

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

  UploadQueueState copyWith({
    List<UploadItem>? items,
    Set<String>? heldForUnmetered,
  }) => UploadQueueState(
    items: items ?? this.items,
    heldForUnmetered: heldForUnmetered ?? this.heldForUnmetered,
  );
}
