import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/upload/pending_upload_store.dart';
import '../../documents/data/document_metadata.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';
import 'upload_item.dart';

export '../data/upload_repository.dart';
export 'upload_item.dart';

/// Sends files to the Instance one after the other, keeps each file's
/// result, retries a failed file with its idempotency key, and in the
/// Built-in Archive follows the Processing Status of stored Documents.
///
/// The Processing Status is polled only while the app is in the
/// foreground ([PollSchedule]), and checked again as soon as it returns
/// there; repeated errors slow the polling down and then stop it until the
/// user asks. Documents still processing are kept in the
/// [PendingUploadStore] and checked again on the
/// next start. It lives as long as the connection,
/// so the results stay when the form is closed.
class UploadController extends Notifier<UploadFormState> {
  /// How often a pending Processing Status is checked.
  static const pollInterval = Duration(seconds: 3);

  final _random = Random.secure();
  var _nextId = 0;
  late PollSchedule _schedule;
  late PendingUploadStore _store;
  List<PendingUpload> _kept = const [];
  bool _polling = false;
  bool _sending = false;
  Future<void>? _restoring;

  @override
  UploadFormState build() {
    // A new connection starts with an empty form.
    final repository = ref.watch(uploadRepositoryProvider);
    _sending = false;
    final schedule = _schedule = PollSchedule(
      onResume: () => unawaited(_poll()),
      onDue: () => unawaited(_poll()),
    );
    ref.onDispose(schedule.dispose);
    _store = ref.read(pendingUploadStoreProvider);
    _kept = const [];
    _restoring = repository == null ? null : _restore();
    return const UploadFormState();
  }

  /// Takes up the Documents still processing when the app last ended and
  /// checks their Processing Status again.
  Future<void> _restore() async {
    final kept = _kept = await _store.read();
    if (!ref.mounted || kept.isEmpty) return;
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

  /// Keeps the Documents still processing for the next app start, writing
  /// only when they changed.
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
    try {
      await _store.write(pending);
      _kept = pending;
    } on Object catch (error) {
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to persist pending uploads',
                detail: '$error',
              ),
        );
      }
    }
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

  /// Sets the title for the draft files.
  void setTitle(String title) {
    if (title == state.metadata.title) return;
    state = state.copyWith(metadata: state.metadata.copyWith(title: title));
  }

  /// Sets or clears the creation date for the draft files.
  void setCreated(DateTime? created) {
    state = state.copyWith(metadata: state.metadata.copyWith(created: created));
  }

  /// Sets or clears the correspondent for the draft files.
  void setCorrespondent(int? id) {
    state = state.copyWith(
      metadata: state.metadata.copyWith(
        correspondentId: id,
        correspondentName: null,
      ),
    );
  }

  /// Sets or clears the document type for the draft files.
  void setDocumentType(int? id) {
    state = state.copyWith(
      metadata: state.metadata.copyWith(
        documentTypeId: id,
        documentTypeName: null,
      ),
    );
  }

  /// Adds or removes tag [id] on the draft files.
  void toggleTag(int id) {
    state = state.copyWith(metadata: state.metadata.toggleTag(id));
  }

  /// Chooses Library [id] for the draft files; changing Library clears tags,
  /// correspondent and document type because those belong to one Library.
  void selectLibrary(int? id) {
    state = state.copyWith(metadata: state.metadata.inLibrary(id));
  }

  /// Sends every file of the draft with the draft metadata, one after the
  /// other, then clears the draft and its metadata.
  Future<void> uploadAll() async {
    if (state.draft.isEmpty) return;
    final draftFiles = state.draft;
    var metadata = state.metadata;
    if (metadata.needsNameResolution) {
      final catalog =
          ref.read(documentMetadataProvider).value ??
          await ref
              .read(documentMetadataProvider.future)
              .catchError((_) => DocumentMetadata.empty);
      if (!ref.mounted) return;
      metadata = metadata.resolvedWith(catalog.inLibrary(metadata.libraryId));
    }
    final items = [
      for (final file in draftFiles)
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

  bool _canTrack() =>
      ref.read(capabilitiesProvider).value?.canTrackProcessing ?? false;

  /// Schedules the next check while any Document is processing. After
  /// failed checks it waits twice as long for each.
  void _schedulePoll() {
    if (_polling) return;
    final processing = state.items.where((i) => i.processing);
    if (processing.isEmpty) return;
    final failures = processing.map((i) => i.checkFailures).reduce(max);
    _schedule.schedule(pollInterval * (1 << failures));
  }

  /// Checks the Processing Status of every stored Document that is still
  /// pending, then schedules the next check while any remains.
  Future<void> _poll() async {
    if (_polling || !ref.mounted) return;
    final repository = ref.read(uploadRepositoryProvider);
    final pending = state.items.where((i) => i.processing).toList();
    if (repository == null || pending.isEmpty) return;
    _schedule.cancel();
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
