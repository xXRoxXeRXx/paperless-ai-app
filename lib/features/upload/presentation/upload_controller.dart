import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/background/app_locks.dart';
import '../../../core/background/device_state.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../documents/presentation/document_invalidation.dart';
import '../data/device_tag_upload.dart';
import '../data/library_upload.dart';
import '../data/upload_ids.dart';
import '../data/upload_item.dart';
import '../data/upload_item_codec.dart';
import '../data/upload_network_rule.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';

export '../data/upload_item.dart';
export '../data/upload_repository.dart';

/// Manages the persistent sequential upload queue: stages files on disk, sends
/// them one by one with an `Idempotency-Key`, supports per-item cancellation
/// and retries, tracks Built-in Archive Processing Status in the foreground,
/// and keeps a lightweight history of completed items across restarts.
///
/// The background run of Watched Folders works on the same stored queue
/// (`UploadQueueSender`). So the controller writes only the items it
/// changed ([UploadQueueStore.merge]), takes in what the background run
/// changed when told so ([QueueChangeSignal]), and sends only while it
/// holds the Account's send lock ([uploadSendLock]). Both leave files of
/// Wi-Fi-only folders in the queue on a metered network
/// ([UploadNetworkRule]).
class UploadController extends Notifier<UploadQueueState> {
  /// How often a pending Processing Status is checked.
  static const pollInterval = Duration(seconds: 3);

  /// How often the network is checked while files wait for an unmetered one.
  static const networkCheckInterval = Duration(seconds: 15);

  /// Maximum number of completed history entries kept across restarts.
  static const maxCompletedHistory = 50;

  late PollSchedule _schedule;
  late PollSchedule _networkCheck;
  late UploadQueueStore _store;
  late UploadStagingStore _staging;
  late WatchedFolderStore _watchedFolders;
  late String _accountId;

  /// Each item as this controller last wrote or took it in.
  Map<String, PersistedUploadItem> _written = const {};

  /// Each item as last read from the store; a stored item that differs was
  /// changed by the background run.
  Map<String, PersistedUploadItem> _seen = const {};
  final Map<String, InstanceCancelToken> _cancelTokens = {};
  bool _polling = false;
  bool _sending = false;

  /// Sending was asked for while [_sending]: it may have looked at the
  /// queue or the network too early to see why, so it looks once more.
  bool _sendAgain = false;
  Future<void>? _restoring;
  Future<void> _persisting = Future.value();
  UploadRepository? _repository;

  /// Whether the build that was current when [repository] was taken still
  /// is: false once the connection changed, such as on an Account switch,
  /// even before the controller rebuilt (`ref.mounted` only turns false
  /// then, and reading `state` would rebuild it for the next Account).
  bool _isCurrent(UploadRepository? repository) =>
      ref.mounted && identical(ref.read(uploadRepositoryProvider), repository);

  @override
  UploadQueueState build() {
    // A new connection rebuilds this same controller instance (so work still
    // running for the earlier one checks [_isCurrent]) and restores whatever
    // belongs to the connected Instance.
    final repository = _repository = ref.watch(uploadRepositoryProvider);
    // Work still running for an earlier connection no longer owns these.
    _sending = false;
    _sendAgain = false;
    _polling = false;
    _cancelTokens.clear();
    final schedule = _schedule = ref.read(pollScheduleProvider)(
      onResume: () {
        unawaited(_poll());
        unawaited(_sendWaiting());
      },
      onDue: () => unawaited(_poll()),
    );
    final networkCheck = _networkCheck = ref.read(networkCheckScheduleProvider)(
      // [_schedule] sends on resume already.
      onResume: () {},
      onDue: () => unawaited(_sendWaiting()),
    );
    _accountId = ref.read(activeAccountIdProvider);
    final changes = ref
        .read(queueChangeSignalProvider)
        .changes
        .where((id) => id == _accountId)
        .listen((_) => unawaited(refreshFromStore()));
    ref.onDispose(() {
      unawaited(changes.cancel());
      schedule.dispose();
      networkCheck.dispose();
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
      _cancelTokens.clear();
    });
    _store = ref.read(uploadQueueStoreProvider);
    _staging = ref.read(uploadStagingStoreProvider);
    _watchedFolders = ref.read(watchedFolderStoreProvider);
    _written = {};
    _seen = {};
    _persisting = Future.value();
    _restoring = repository == null ? null : _restore();
    return const UploadQueueState();
  }

  /// Restores persisted queue items and lightweight history on app start,
  /// resuming any waiting/interrupted uploads and processing status polls.
  Future<void> _restore() async {
    final repository = _repository;
    final staging = _staging;
    final stored = await _store.read();
    if (!_isCurrent(repository)) return;
    await _absorb(stored, repository, staging);
  }

  /// Takes in the changes another isolate (the background run of Watched
  /// Folders) made to the stored queue, then goes on with what is left.
  Future<void> refreshFromStore() async {
    final repository = _repository;
    final staging = _staging;
    await _restoring;
    if (!_isCurrent(repository) || repository == null) return;
    final stored = await _store.read();
    if (!_isCurrent(repository)) return;
    await _absorb(stored, repository, staging);
    // The background run may have given up the send lock.
    unawaited(_sendWaiting());
  }

  /// Puts every [stored] item this controller has not seen in that form
  /// into the queue, unless it is sending that item itself; then polls and
  /// sends what that calls for.
  Future<void> _absorb(
    List<PersistedUploadItem> stored,
    UploadRepository? repository,
    UploadStagingStore staging,
  ) async {
    final taken = <UploadItem>[];
    for (final entry in stored) {
      if (_seen[entry.id] == entry) continue;
      _seen = {..._seen, entry.id: entry};
      if (_written[entry.id] == entry) continue;
      if (_cancelTokens.containsKey(entry.id)) continue;
      final path = entry.stagedPath;
      final stagedExists = path != null && await staging.exists(path);
      if (!_isCurrent(repository)) return;
      taken.add(
        restoreUploadItem(entry, staging: staging, stagedExists: stagedExists),
      );
    }
    if (taken.isEmpty) return;
    final byId = {for (final item in taken) item.id: item};
    _written = {
      ..._written,
      for (final item in taken) item.id: persistUploadItem(item),
    };
    final known = {for (final item in state.items) item.id};
    state = state.copyWith(
      items: [
        for (final item in state.items) byId[item.id] ?? item,
        for (final item in taken)
          if (!known.contains(item.id)) item,
      ],
    );
    if (taken.any((i) => i.reachedInstance)) _documentsAdded();
    unawaited(_poll());
    unawaited(_sendWaiting());
  }

  /// The SHA-256 of every file from a Watched Folder that is in the queue,
  /// whatever became of it, once the queue kept from the last start is
  /// restored: as this controller holds it, and as stored, which also has
  /// what the background run queued and this controller has not taken in
  /// yet (see [queuedWatchedHashesIn]).
  Future<Set<String>> queuedWatchedHashes() async {
    await _restoring;
    final stored = await _store.read();
    return {
      for (final item in state.items) ?item.origin?.sha256,
      ...queuedWatchedHashesIn(stored),
    };
  }

  /// Stages [files] into app-owned storage, appends them to the queue, and
  /// starts sending immediately. Each keeps the Account's upload Library
  /// as it is now ([uploadLibraryProvider]), so a retry goes to the same
  /// place.
  Future<void> enqueue(List<UploadFile> files) =>
      _enqueue([for (final file in files) (file, null)], _repository);

  /// Like [enqueue], for files found in a Watched Folder, each with its
  /// origin. A file whose folder has its own upload Library in
  /// [libraries] (by folder id) keeps that one instead of the Account's.
  ///
  /// [accountId] is the Account the files were looked for. Reading them
  /// takes a while: when another Account, or none, is active by now, none
  /// is queued and this returns false. The same Account signed in again, or
  /// switched back to, still gets them.
  Future<bool> enqueueFromWatchedFolders(
    List<(UploadFile, UploadOrigin)> files, {
    required String accountId,
    Map<String, UploadLibrary> libraries = const {},
  }) async {
    if (!ref.mounted || ref.read(activeAccountIdProvider) != accountId) {
      return false;
    }
    final repository = ref.read(uploadRepositoryProvider);
    // Signed out: the active Account id then says nothing.
    if (repository == null) return false;
    return _enqueue(files, repository, folderLibraries: libraries);
  }

  /// Queues [files] for the connection of [repository]; false, with none
  /// of them queued, once that is no longer the current one.
  Future<bool> _enqueue(
    List<(UploadFile, UploadOrigin?)> files,
    UploadRepository? repository, {
    Map<String, UploadLibrary> folderLibraries = const {},
  }) async {
    // An Account switch before or while staging must not add these files
    // to the next Account (see [_isCurrent]).
    if (!_isCurrent(repository)) return false;
    if (files.isEmpty) return true;
    final staging = _staging;
    await _restoring;
    if (!_isCurrent(repository)) return false;

    final accountLibrary = await _currentLibrary();
    if (!_isCurrent(repository)) return false;
    UploadLibrary? libraryOf(UploadOrigin? origin) {
      final own = folderLibraries[origin?.folderId];
      return own == null ? accountLibrary : _withCurrentName(own);
    }

    final now = ref.read(nowProvider)();
    final ids = ref.read(uploadIdsProvider);
    final added = <UploadItem>[];
    // Gives up for an Account switched from: none of these files is queued,
    // so the files already staged go too.
    void abandon([String? alsoStaged]) {
      for (final path in [
        for (final item in added) ?item.request?.stagedPath,
        ?alsoStaged,
      ]) {
        unawaited(_deleteStaged(path, from: staging));
      }
    }

    for (final (file, origin) in files) {
      final id = ids.newItemId();
      final key = ids.newIdempotencyKey();
      try {
        final staged = await staging.stage(id, file);
        if (!_isCurrent(repository)) {
          abandon(staged.path);
          return false;
        }
        added.add(
          UploadItem(
            id: id,
            fileName: file.name,
            createdAt: now,
            origin: origin,
            library: libraryOf(origin),
            phase: WaitingPhase(
              UploadRequest(
                file: staging.openStaged(staged),
                idempotencyKey: key,
                stagedPath: staged.path,
              ),
            ),
          ),
        );
      } on Object catch (error) {
        if (!_isCurrent(repository)) {
          abandon();
          return false;
        }
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to stage upload file',
                detail: describeErrorForLog(error),
              ),
        );
        added.add(
          UploadItem(
            id: id,
            fileName: file.name,
            createdAt: now,
            origin: origin,
            library: libraryOf(origin),
            phase: SendFailedPhase(error: error),
          ),
        );
      }
    }

    if (!_isCurrent(repository)) {
      abandon();
      return false;
    }
    state = state.copyWith(items: _trimHistory([...state.items, ...added]));
    unawaited(_persist());
    unawaited(_sendWaiting());
    return true;
  }

  /// Cancels a waiting or currently uploading item and deletes its staged
  /// file. One from a Watched Folder is not uploaded from one again (see
  /// [_dropFromQueue]).
  Future<void> cancel(String id) async {
    final item = _item(id);
    if (item == null || !item.canCancel) return;
    _cancelTokens.remove(id)?.cancel();
    await _dropFromQueue(item);
  }

  /// Removes a non-active item (failed, rejected, completed, etc.) from the
  /// queue and deletes any staged file still on disk. One from a Watched
  /// Folder is not uploaded from one again (see [_dropFromQueue]).
  Future<void> remove(String id) async {
    final item = _item(id);
    if (item == null || !item.canRemove) return;
    await _dropFromQueue(item);
  }

  /// Takes [item] out of the queue. A file from a Watched Folder the user
  /// took out enters the upload record first, so the next sync, which
  /// would find it in neither, does not queue it again.
  Future<void> _dropFromQueue(UploadItem item) async {
    final stagedPath = item.request?.stagedPath;
    _removeFromState(item.id);
    if (stagedPath != null) {
      unawaited(_deleteStaged(stagedPath));
    }
    if (item.origin case final origin?) {
      await _recordUploaded(origin.sha256);
    }
    await _persist();
  }

  /// Sends the failed item [id] again with the same idempotency key, or
  /// checks its Processing Status again when that failed.
  Future<void> retry(String id) async {
    final item = _item(id);
    if (item == null || !item.canRetry) return;
    final wasStatusUnknown = item.stage == UploadStage.statusUnknown;
    _update(id, _resetForRetry);
    unawaited(_persist());
    if (wasStatusUnknown) {
      await _poll();
    } else {
      await _sendWaiting();
    }
  }

  /// Retries every retryable failed or status-unknown item in the queue.
  Future<void> retryAllFailed() async {
    var hasUploadToSend = false;
    var hasStatusToPoll = false;
    final nextItems = <UploadItem>[];
    for (final item in state.items) {
      if (!item.canRetry) {
        nextItems.add(item);
        continue;
      }
      if (item.stage == UploadStage.statusUnknown) {
        hasStatusToPoll = true;
      } else {
        hasUploadToSend = true;
      }
      nextItems.add(item.withPhase(_resetForRetry(item.phase)));
    }
    if (!hasUploadToSend && !hasStatusToPoll) return;
    state = state.copyWith(items: nextItems);
    unawaited(_persist());
    if (hasStatusToPoll) unawaited(_poll());
    if (hasUploadToSend) await _sendWaiting();
  }

  /// The phase a retryable item in [phase] is retried from.
  static UploadPhase _resetForRetry(UploadPhase phase) => switch (phase) {
    ProcessingPhase(:final target) => ProcessingPhase(target),
    SendFailedPhase(
      :final request?,
      :final error,
      :final afterLostAnswer,
      :final afterServerError,
    ) =>
      WaitingPhase(
        request,
        afterLostAnswer: afterLostAnswer || answerMayBeLost(error),
        afterServerError: afterServerError || error is InternalError,
      ),
    _ => phase,
  };

  /// Checks the Processing Status of pending Documents now, for example
  /// when the Uploads screen opens.
  Future<void> checkStatusNow() => _poll();

  /// Removes all completed items (active and problem items stay).
  Future<void> clearCompleted() async {
    final remaining = [
      for (final item in state.items)
        if (!item.isCompleted) item,
    ];
    if (remaining.length == state.items.length) return;
    state = state.copyWith(items: remaining);
    await _persist();
  }

  /// Sends the waiting files the network allows now, for example after a
  /// Watched Folder was let use mobile data.
  Future<void> sendAllowed() => _sendWaiting();

  /// The first waiting file that may be sent on the network now; null when
  /// there is none. Files held for an unmetered network are noted in the
  /// state, and the network is checked again later while there are any.
  Future<UploadItem?> _nextToSend(UploadRepository? repository) async {
    UploadNetworkRule? rule;
    if (state.items.any((i) => i.waiting && i.origin != null)) {
      final metered = await ref.read(deviceStateProvider).isMeteredNetwork();
      if (!_isCurrent(repository)) return null;
      rule = await UploadNetworkRule.read(_watchedFolders, metered: metered);
      if (!_isCurrent(repository)) return null;
    }
    // Read only now: the queue may have changed meanwhile. A file from a
    // Watched Folder added since then waits for the next look.
    bool allowed(UploadItem item) =>
        item.origin == null || (rule?.allows(item.origin) ?? false);
    final waiting = state.items.where((i) => i.waiting).toList();
    final held = {
      for (final item in waiting)
        if (!allowed(item)) item.id,
    };
    if (!setEquals(held, state.heldForUnmetered)) {
      state = state.copyWith(heldForUnmetered: held);
    }
    if (held.isNotEmpty) _networkCheck.schedule(networkCheckInterval);
    return waiting.where(allowed).firstOrNull;
  }

  Future<void> _sendWaiting() async {
    if (_sending) {
      _sendAgain = true;
      return;
    }
    if (!state.items.any((i) => i.waiting)) return;
    final repository = _repository;
    _sending = true;
    _sendAgain = false;
    AppLockLease? lease;
    try {
      // With every file held, the background run keeps the lock to itself.
      if (await _nextToSend(repository) == null) return;
      // The background run may be sending this queue: it says when it is
      // done, and the files left are sent then.
      lease = await ref
          .read(appLocksProvider)
          .tryHold(uploadSendLock(_accountId));
      if (lease == null) return;
      // The background run may have sent these files just before it gave
      // up the lock: what it stored is taken in before anything is sent.
      final stored = await _store.read();
      if (!_isCurrent(repository)) return;
      await _absorb(stored, repository, _staging);
      while (_isCurrent(repository) && _schedule.isForeground) {
        // Asked before each file: the network may have changed.
        final next = await _nextToSend(repository);
        if (next == null || !_schedule.isForeground) break;
        await _send(next);
      }
    } finally {
      await lease?.release();
      // A newer build resets the flag and may be sending already.
      if (_isCurrent(repository)) {
        _sending = false;
        if (_sendAgain) unawaited(_sendWaiting());
      }
    }
  }

  Future<void> _send(UploadItem item) async {
    final repository = _repository;
    final phase = item.phase;
    if (repository == null ||
        !_isCurrent(repository) ||
        phase is! WaitingPhase) {
      return;
    }
    final WaitingPhase(:request, :afterLostAnswer, :afterServerError) = phase;

    final cancelToken = InstanceCancelToken();
    _cancelTokens[item.id] = cancelToken;
    _update(
      item.id,
      (_) => SendingPhase(
        request,
        afterLostAnswer: afterLostAnswer,
        afterServerError: afterServerError,
      ),
    );
    unawaited(_persist(repository));

    try {
      final (:result, :sentToDefault, :sentToLibrary) = await uploadToLibrary(
        (libraryId) => uploadWithDeviceTag(
          repository,
          request.file,
          origin: item.origin,
          folders: _watchedFolders,
          idempotencyKey: request.idempotencyKey,
          afterLostAnswer: afterLostAnswer || afterServerError,
          libraryId: libraryId,
          cancelToken: cancelToken,
          onProgress: (sent) {
            if (!_isCurrent(repository)) return;
            _update(
              item.id,
              (phase) => phase is SendingPhase
                  ? SendingPhase(
                      request,
                      progress: sent,
                      afterLostAnswer: afterLostAnswer,
                      afterServerError: afterServerError,
                    )
                  : phase,
            );
          },
        ),
        library: item.library,
        capabilities: ref.read(capabilitiesProvider).current,
      );
      _cancelTokens.remove(item.id);
      if (!_isCurrent(repository) || _item(item.id) == null) return;

      final phase = phaseAfterUpload(
        result,
        request,
        afterLostAnswer: afterLostAnswer,
        afterServerError: afterServerError,
        canTrack: _canTrack(),
      );
      // A file sent starts its count of failed runs over.
      _update(
        item.id,
        (_) => phase,
        failedRuns: phase is SendFailedPhase ? null : 0,
        sentToDefaultLibrary: sentToDefault,
      );
      if (item.origin case final origin? when item.withPhase(phase).settled) {
        unawaited(_recordUploaded(origin.sha256));
      }
      // The folder's own Library took the file: a later loss is told
      // again. Only the background run tells of a loss.
      if ((item.origin, item.library) case (final origin?, final library?)
          when sentToLibrary) {
        unawaited(_noteLibraryAvailable(origin.folderId, library));
      }
      if (phase is! SendFailedPhase && request.stagedPath != null) {
        unawaited(_deleteStaged(request.stagedPath!));
      }
      state = state.copyWith(items: _trimHistory(state.items));
      // After a 5xx, a duplicate may be what that attempt stored.
      if (phase is ProcessingPhase ||
          phase is StoredPhase ||
          (phase is DuplicatePhase && afterServerError)) {
        _documentsAdded();
      }
      if (phase is ProcessingPhase) _schedulePoll();
      unawaited(_persist(repository));
    } on InstanceRequestCancelled {
      _cancelTokens.remove(item.id);
      // Item was already removed by cancel().
    } on Object catch (error) {
      _cancelTokens.remove(item.id);
      if (!_isCurrent(repository) || _item(item.id) == null) return;
      final lostAnswer = answerMayBeLost(error);
      _update(
        item.id,
        (_) => !_schedule.isForeground && lostAnswer
            // Socket dropped while backgrounded: re-queue for automatic
            // resume when the app returns to the foreground.
            ? WaitingPhase(
                request,
                afterLostAnswer: true,
                afterServerError: afterServerError,
              )
            : SendFailedPhase(
                request: request,
                error: error,
                afterLostAnswer: afterLostAnswer || lostAnswer,
                afterServerError: afterServerError || error is InternalError,
              ),
      );
      unawaited(_persist(repository));
    }
  }

  /// Adds [sha256] to the upload record of the Account's Watched Folders:
  /// the file is never uploaded from one again (see [UploadItem.settled]).
  Future<void> _recordUploaded(String sha256) async {
    try {
      await _watchedFolders.update(
        (state) => state.copyWith(uploaded: {...state.uploaded, sha256}),
      );
    } on Object catch (error) {
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to record a Watched Folder upload',
                detail: describeErrorForLog(error),
              ),
        );
      }
    }
  }

  Future<void> _noteLibraryAvailable(
    String folderId,
    UploadLibrary library,
  ) async {
    try {
      await noteFolderLibrary(
        _watchedFolders,
        folderId: folderId,
        library: library,
        available: true,
      );
    } on Object catch (error) {
      unawaited(
        ref
            .read(appLoggerProvider)
            .warning(
              'upload',
              'Failed to update a Watched Folder',
              detail: describeErrorForLog(error),
            ),
      );
    }
  }

  /// Refreshes the views showing Documents, which now hold a new one or
  /// its processed metadata.
  void _documentsAdded() =>
      ref.read(documentInvalidationProvider).documentsAdded();

  /// The Account's upload Library for a file queued now, under the name
  /// the Instance gives it now; null for the Instance's default Library,
  /// also when the setting cannot be read.
  Future<UploadLibrary?> _currentLibrary() async {
    final UploadLibrary? chosen;
    try {
      chosen = await ref.read(uploadLibraryProvider.future);
    } on Object {
      return null;
    }
    if (chosen == null || !ref.mounted) return chosen;
    return _withCurrentName(chosen);
  }

  /// [library] under the name the Instance gives it now; as kept when the
  /// Instance no longer offers it.
  UploadLibrary _withCurrentName(UploadLibrary library) {
    final current = ref
        .read(capabilitiesProvider)
        .current
        ?.uploadLibraries
        .where((l) => l.id == library.id)
        .firstOrNull;
    return current == null
        ? library
        : UploadLibrary(id: current.id, name: current.name);
  }

  bool _canTrack() =>
      ref.read(capabilitiesProvider).current?.canTrackProcessing ?? false;

  /// Schedules the next check while any Document is processing. After
  /// failed checks it waits twice as long for each.
  void _schedulePoll() {
    if (_polling) return;
    final failures = [
      for (final item in state.items)
        if (item.phase case ProcessingPhase(
          :final checkFailures,
          statusUnknown: false,
        ))
          checkFailures,
    ];
    if (failures.isEmpty) return;
    _schedule.schedule(pollInterval * (1 << failures.reduce(max)));
  }

  /// Checks the Processing Status of every stored Document that is still
  /// pending, then schedules the next check while any remains.
  Future<void> _poll() async {
    final repository = _repository;
    if (_polling || !_isCurrent(repository)) return;
    final pending = state.items.where((i) => i.processing).toList();
    if (repository == null || pending.isEmpty) return;
    _schedule.cancel();
    _polling = true;
    var ended = false;
    try {
      for (final item in pending) {
        final followed = item.phase as ProcessingPhase;
        final target = followed.target;
        final id = followed.documentId;
        try {
          final update = await repository.fetchProcessingUpdate(target);
          if (!_isCurrent(repository)) return;
          _updateProcessing(
            item.id,
            (_) => update == null
                ? ProcessingPhase(target)
                : StoredPhase(update.documentId ?? id, status: update.status),
          );
          if (update != null) ended = true;
        } on InstanceError catch (error) {
          if (!_isCurrent(repository)) return;
          _updateProcessing(
            item.id,
            (phase) => error is NotFoundError || error is MissingScopeError
                // Gone, or no longer readable: nothing left to follow.
                ? StoredPhase(id)
                // Unreachable for now: tried again later, then given up.
                : ProcessingPhase(
                    target,
                    checkFailures: phase.checkFailures + 1,
                  ),
          );
        }
      }
    } finally {
      // A newer build may be polling already; it owns the flag now.
      if (_isCurrent(repository)) _polling = false;
    }
    if (!_isCurrent(repository)) return;
    state = state.copyWith(items: _trimHistory(state.items));
    // Processing gave the Documents their title, tags and other metadata.
    if (ended) _documentsAdded();
    _schedulePoll();
    await _persist(repository);
  }

  /// Writes the queue to the store of the connection that was current when
  /// [repository] was taken (by default now), unless that changed meanwhile.
  ///
  /// One write at a time: each is based on what the one before stored.
  Future<void> _persist([UploadRepository? repository]) {
    final current = repository ?? _repository;
    final write = _persisting.then((_) => _persistNow(current));
    _persisting = write.catchError((Object _) {});
    return write;
  }

  Future<void> _persistNow(UploadRepository? current) async {
    final store = _store;
    await _restoring;
    if (!_isCurrent(current) || !identical(store, _store)) return;
    final snapshot = {
      for (final item in state.items) item.id: persistUploadItem(item),
    };
    final written = _written;
    final changed = [
      for (final MapEntry(key: id, value: item) in snapshot.entries)
        if (written[id] != item) item,
    ];
    final removed = {
      for (final id in written.keys)
        if (!snapshot.containsKey(id)) id,
    };
    if (changed.isEmpty && removed.isEmpty) return;
    _written = snapshot;
    try {
      // An item the background run changed since it was last read keeps
      // that change; [_absorb] takes it in.
      final stored = await store.merge(
        changed: changed,
        removed: removed,
        basedOn: _seen,
      );
      if (!_isCurrent(current)) return;
      final storedById = {for (final item in stored) item.id: item};
      _seen = {
        ..._seen,
        for (final item in changed)
          if (storedById[item.id] == item) item.id: item,
      }..removeWhere((id, _) => removed.contains(id));
      await _absorb(stored, current, _staging);
    } on Object catch (error) {
      // Written again with the next change.
      if (_isCurrent(current)) _written = written;
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to persist upload queue',
                detail: describeErrorForLog(error),
              ),
        );
      }
    }
  }

  /// Deletes the staged file at [path] from [from], the staging of the
  /// current Account unless given.
  Future<void> _deleteStaged(String path, {UploadStagingStore? from}) async {
    try {
      await (from ?? _staging).delete(path);
    } on Object catch (error) {
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to delete staged upload file',
                detail: describeErrorForLog(error),
              ),
        );
      }
    }
  }

  /// Caps the completed history at [maxCompletedHistory] newest items while
  /// never dropping active or problem items.
  List<UploadItem> _trimHistory(List<UploadItem> items) {
    final completed = [
      for (final item in items)
        if (item.isCompleted) item,
    ];
    if (completed.length <= maxCompletedHistory) return items;
    completed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final keepCompletedIds = {
      for (final item in completed.take(maxCompletedHistory)) item.id,
    };
    return [
      for (final item in items)
        if (!item.isCompleted || keepCompletedIds.contains(item.id)) item,
    ];
  }

  UploadItem? _item(String id) =>
      state.items.where((i) => i.id == id).firstOrNull;

  /// Moves item [id], if still queued, to the phase [change] makes of its
  /// current one.
  void _update(
    String id,
    UploadPhase Function(UploadPhase phase) change, {
    int? failedRuns,
    bool? sentToDefaultLibrary,
  }) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          item.id == id
              ? item.withPhase(
                  change(item.phase),
                  failedRuns: failedRuns,
                  sentToDefaultLibrary: sentToDefaultLibrary,
                )
              : item,
      ],
    );
  }

  /// Like [_update], while item [id] is still processing.
  void _updateProcessing(
    String id,
    UploadPhase Function(ProcessingPhase phase) change,
  ) => _update(id, (phase) => phase is ProcessingPhase ? change(phase) : phase);

  void _removeFromState(String id) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.id != id) item,
      ],
    );
  }
}

/// The upload queue's state for the current connection.
final uploadControllerProvider =
    NotifierProvider<UploadController, UploadQueueState>(UploadController.new);
