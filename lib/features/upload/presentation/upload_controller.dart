import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/session_info.dart';
import '../../../core/unset.dart';
import '../../../core/upload/pending_upload_store.dart';
import '../data/upload_repository.dart';

export '../data/upload_repository.dart';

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

/// The upload form's state: the files chosen but not sent yet ([draft])
/// and the files sent so far ([items]).
class UploadFormState {
  const UploadFormState({this.draft = const [], this.items = const []});

  final List<UploadFile> draft;
  final List<UploadItem> items;

  UploadFormState copyWith({
    List<UploadFile>? draft,
    List<UploadItem>? items,
  }) => UploadFormState(draft: draft ?? this.draft, items: items ?? this.items);
}

/// Sends files to the Instance one after the other, keeps each file's
/// result, retries a failed file with its idempotency key, and in the
/// Built-in Archive follows the Processing Status of stored Documents.
///
/// The Processing Status is polled only while the app is in the
/// foreground, and checked again as soon as it returns there; repeated
/// errors slow the polling down and then stop it until the user asks.
/// Documents still processing are kept in the [PendingUploadStore] and
/// checked again on the next start. It lives as long as the connection,
/// so the results stay when the form is closed.
class UploadController extends Notifier<UploadFormState> {
  /// How often a pending Processing Status is checked.
  static const pollInterval = Duration(seconds: 3);

  final _random = Random.secure();
  var _nextId = 0;
  var _foreground = true;
  Timer? _pollTimer;
  bool _polling = false;
  bool _sending = false;
  Future<void>? _restoring;

  /// What the [PendingUploadStore] holds, as last written or read.
  List<PendingUpload> _kept = const [];

  @override
  UploadFormState build() {
    // A new connection starts with an empty form.
    final repository = ref.watch(uploadRepositoryProvider);
    _foreground = true;
    _pollTimer = null;
    _sending = false;
    final lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        unawaited(_poll());
      },
      onHide: () {
        _foreground = false;
        _pollTimer?.cancel();
        _pollTimer = null;
      },
    );
    ref.onDispose(() {
      lifecycle.dispose();
      _pollTimer?.cancel();
    });
    _restoring = repository == null ? null : _restore();
    return const UploadFormState();
  }

  /// Takes up the Documents still processing when the app last ended and
  /// checks their Processing Status again.
  Future<void> _restore() async {
    final kept = await ref.read(pendingUploadStoreProvider).read();
    if (!ref.mounted || kept.isEmpty) return;
    _kept = kept;
    state = state.copyWith(
      items: [
        for (final pending in kept) UploadItem.restored(_nextId++, pending),
        ...state.items,
      ],
    );
    // Not awaited: the check ends by keeping what is still pending, which
    // waits for this restore.
    unawaited(_poll());
  }

  /// Keeps the Documents still processing for the next app start.
  Future<void> _keepPending() async {
    await _restoring;
    if (!ref.mounted) return;
    final pending = [
      for (final item in state.items)
        if (item.pendingOnInstance)
          PendingUpload(
            documentId: item.storedDocumentId!,
            fileName: item.fileName,
          ),
    ];
    if (listEquals(pending, _kept)) return;
    _kept = pending;
    await ref.read(pendingUploadStoreProvider).write(pending);
  }

  /// Adds [files] to the files waiting to be sent. Every way into the
  /// upload form (file picker, share menu, camera scan) ends here.
  void addFiles(List<UploadFile> files) {
    if (files.isEmpty) return;
    state = state.copyWith(draft: [...state.draft, ...files]);
  }

  /// Takes [file] out of the files waiting to be sent.
  void removeFile(UploadFile file) {
    state = state.copyWith(draft: [...state.draft]..remove(file));
  }

  /// Sends every file of the draft with [metadata], one after the other.
  Future<void> uploadAll(UploadMetadata metadata) async {
    if (state.draft.isEmpty) return;
    final items = [
      for (final file in state.draft)
        UploadItem.toSend(
          _nextId++,
          UploadRequest(
            file: file,
            metadata: metadata,
            idempotencyKey: _newKey(),
          ),
        ),
    ];
    state = UploadFormState(items: [...state.items, ...items]);
    await _sendWaiting();
  }

  /// Sends the failed file [id] again, with the same idempotency key, or
  /// checks its Processing Status again when that failed.
  Future<void> retry(int id) async {
    final item = _item(id);
    if (item == null || !item.canRetry) return;
    if (item.stage == UploadStage.statusUnknown) {
      _update(id, (i) => i.copyWith(checkFailures: 0));
      await _poll();
      return;
    }
    _update(
      id,
      (i) => i.copyWith(
        progress: 0,
        result: null,
        error: null,
        afterLostAnswer: i.afterLostAnswer || _answerMayBeLost(i.error),
      ),
    );
    await _sendWaiting();
  }

  /// The attempt that failed with [error] got no answer, so it may have
  /// stored the file. An answer from the Instance (any HTTP status) means
  /// it did not.
  static bool _answerMayBeLost(Object? error) => switch (error) {
    null => false,
    UnreachableError() || TimeoutError() => true,
    InstanceError() => false,
    _ => true,
  };

  /// Checks the Processing Status of pending Documents now, for example
  /// when the upload form opens again.
  Future<void> checkStatusNow() => _poll();

  /// Forgets the files that are finished; files still being sent or
  /// processed stay.
  void clearFinished() {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (!item.finished) item,
      ],
    );
  }

  Future<void> _sendWaiting() async {
    if (_sending) return;
    _sending = true;
    try {
      while (ref.mounted) {
        final next = state.items.where((i) => i.waiting).firstOrNull;
        if (next == null) break;
        await _send(next);
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> _send(UploadItem item) async {
    final repository = ref.read(uploadRepositoryProvider);
    final request = item.request;
    if (repository == null || request == null) return;
    _update(item.id, (i) => i.copyWith(sending: true, progress: 0));
    try {
      var result = await repository.upload(
        request.file,
        request.metadata,
        idempotencyKey: request.idempotencyKey,
        onProgress: (sent) {
          if (ref.mounted) _update(item.id, (i) => i.copyWith(progress: sent));
        },
      );
      if (!ref.mounted) return;
      // The lost attempt stored the file: the Instance names it as a
      // duplicate of itself. Followed like any stored file.
      if (item.afterLostAnswer) {
        if (result case UploadDuplicate(:final documentId?)) {
          result = UploadStored(documentId);
        }
      }
      final track = result is UploadStored && _canTrack();
      _update(
        item.id,
        (i) => i.copyWith(
          sending: false,
          progress: 1,
          result: result,
          tracking: track,
        ),
      );
      if (track) {
        _schedulePoll();
        unawaited(_keepPending());
      }
    } on Object catch (error) {
      if (!ref.mounted) return;
      _update(item.id, (i) => i.copyWith(sending: false, error: error));
    }
  }

  /// Processing Status can be followed in the Built-in Archive with read
  /// access; Companion Mode returns no Document to follow.
  bool _canTrack() {
    final caps = ref.read(capabilitiesProvider).value;
    return caps != null &&
        caps.archiveMode == ArchiveMode.builtIn &&
        caps.canRead;
  }

  /// Schedules the next check while any Document is processing. After
  /// failed checks it waits twice as long for each.
  void _schedulePoll() {
    if (!_foreground || _pollTimer != null || _polling) return;
    final processing = state.items.where((i) => i.processing);
    if (processing.isEmpty) return;
    final failures = processing.map((i) => i.checkFailures).reduce(max);
    _pollTimer = Timer(pollInterval * (1 << failures), () {
      _pollTimer = null;
      unawaited(_poll());
    });
  }

  /// Checks the Processing Status of every stored Document that is still
  /// pending, then schedules the next check while any remains.
  Future<void> _poll() async {
    if (_polling || !ref.mounted) return;
    final repository = ref.read(uploadRepositoryProvider);
    final pending = state.items.where((i) => i.processing).toList();
    if (repository == null || pending.isEmpty) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _polling = true;
    try {
      for (final item in pending) {
        final id = item.storedDocumentId!;
        try {
          final status = await repository.fetchStatus(id);
          if (!ref.mounted) return;
          _update(item.id, (i) => i.copyWith(status: status, checkFailures: 0));
        } on InstanceError catch (error) {
          if (!ref.mounted) return;
          _update(
            item.id,
            (i) => error is NotFoundError || error is MissingScopeError
                // Gone, or no longer readable: nothing left to follow.
                ? i.copyWith(tracking: false)
                // Unreachable for now: tried again later, then given up.
                : i.copyWith(checkFailures: i.checkFailures + 1),
          );
        }
      }
    } finally {
      _polling = false;
    }
    if (!ref.mounted) return;
    _schedulePoll();
    await _keepPending();
  }

  UploadItem? _item(int id) => state.items.where((i) => i.id == id).firstOrNull;

  void _update(int id, UploadItem Function(UploadItem) change) {
    state = state.copyWith(
      items: [
        for (final item in state.items) item.id == id ? change(item) : item,
      ],
    );
  }

  String _newKey() => [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// The upload form's state for the current connection.
final uploadControllerProvider =
    NotifierProvider<UploadController, UploadFormState>(UploadController.new);
