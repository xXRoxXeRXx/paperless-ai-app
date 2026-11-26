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

/// One file sent (or being sent) to the Instance, with what happened.
class UploadItem {
  const UploadItem({
    required this.id,
    required this.file,
    required this.metadata,
    required this.idempotencyKey,
    this.sending = false,
    this.progress = 0,
    this.result,
    this.error,
    this.tracking = false,
    this.status,
    this.afterLostAnswer = false,
  });

  /// A Document stored before the app last ended whose processing had not
  /// ended then; followed again from its Processing Status.
  factory UploadItem.restored(int id, PendingUpload pending) => UploadItem(
    id: id,
    file: UploadFile.fromBytes(Uint8List(0), name: pending.fileName),
    metadata: const UploadMetadata(),
    idempotencyKey: '',
    result: UploadStored(pending.documentId),
    tracking: true,
  );

  /// Local id, unique while the app runs.
  final int id;
  final UploadFile file;
  final UploadMetadata metadata;

  /// Sent with every attempt of this file, so a retry never stores it
  /// twice.
  final String idempotencyKey;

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

  /// Not sent yet and not failed: waits for its turn.
  bool get waiting => !sending && result == null && error == null;

  /// The request failed or the Instance could not store the file.
  bool get canRetry => !sending && (error != null || result is UploadFailed);

  /// A stored Document whose processing has not ended yet.
  bool get processing => tracking && status == null && result is UploadStored;

  /// Stored on the Instance and followed, but its processing has not ended:
  /// kept across app starts so it is checked again.
  bool get pendingOnInstance =>
      tracking && status == null && result is UploadStored;

  /// Nothing more happens to this file.
  bool get finished => !sending && !waiting && !canRetry && !processing;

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
  }) => UploadItem(
    id: id,
    file: file,
    metadata: metadata,
    idempotencyKey: idempotencyKey,
    sending: sending ?? this.sending,
    progress: progress ?? this.progress,
    result: identical(result, unset) ? this.result : result as UploadResult?,
    error: identical(error, unset) ? this.error : error,
    tracking: tracking ?? this.tracking,
    status: identical(status, unset)
        ? this.status
        : status as ProcessingStatus?,
    afterLostAnswer: afterLostAnswer ?? this.afterLostAnswer,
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
/// foreground, and checked again as soon as it returns there. It lives as
/// long as the connection, so the results stay when the form is closed.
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
            documentId: (item.result! as UploadStored).documentId,
            fileName: item.file.name,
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
        UploadItem(
          id: _nextId++,
          file: file,
          metadata: metadata,
          idempotencyKey: _newKey(),
        ),
    ];
    state = UploadFormState(items: [...state.items, ...items]);
    await _sendWaiting();
  }

  /// Sends the failed file [id] again, with the same idempotency key.
  Future<void> retry(int id) async {
    final item = _item(id);
    if (item == null || !item.canRetry) return;
    _update(
      id,
      (i) => i.copyWith(
        progress: 0,
        result: null,
        error: null,
        afterLostAnswer: i.afterLostAnswer || i.error != null,
      ),
    );
    await _sendWaiting();
  }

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
    if (repository == null) return;
    _update(item.id, (i) => i.copyWith(sending: true, progress: 0));
    try {
      var result = await repository.upload(
        item.file,
        item.metadata,
        idempotencyKey: item.idempotencyKey,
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

  void _schedulePoll() {
    if (!_foreground || _pollTimer != null || _polling) return;
    if (!state.items.any((i) => i.processing)) return;
    _pollTimer = Timer(pollInterval, () {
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
        final id = (item.result! as UploadStored).documentId;
        try {
          final status = await repository.fetchStatus(id);
          if (!ref.mounted) return;
          if (status != null) {
            _update(item.id, (i) => i.copyWith(status: status));
          }
        } on NotFoundError {
          // Gone, or no longer readable: nothing left to follow.
          if (ref.mounted) _update(item.id, (i) => i.copyWith(tracking: false));
        } on MissingScopeError {
          if (ref.mounted) _update(item.id, (i) => i.copyWith(tracking: false));
        } on InstanceError {
          // Unreachable for now: tried again on the next round.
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
