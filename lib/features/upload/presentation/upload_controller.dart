import 'dart:async';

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
import '../data/queued_file_send.dart';
import '../data/stored_queue_sync.dart';
import '../data/upload_history.dart';
import '../data/upload_ids.dart';
import '../data/upload_item.dart';
import '../data/upload_network_rule.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';
import 'processing_poller.dart';

export '../data/upload_item.dart';
export '../data/upload_repository.dart';

/// Manages the persistent sequential upload queue: stages files on disk, sends
/// them one by one with an `Idempotency-Key`, supports per-item cancellation
/// and retries, tracks Built-in Archive Processing Status in the foreground,
/// and keeps a lightweight history of completed items across restarts.
///
/// The background run of Watched Folders works on the same stored queue
/// (`UploadQueueSender`). So the controller shares it through
/// [StoredQueueSync], takes in what the background run changed when told
/// so ([QueueChangeSignal]), and sends only while it holds the Account's
/// send lock ([uploadSendLock]). Both leave files of Wi-Fi-only folders in
/// the queue on a metered network ([UploadNetworkRule]).
class UploadController extends Notifier<UploadQueueState> {
  /// How often a pending Processing Status is checked.
  static const pollInterval = ProcessingPoller.interval;

  /// How often the network is checked while files wait for an unmetered one.
  static const networkCheckInterval = Duration(seconds: 15);

  /// How long after a failed save it is tried again.
  static const saveRetryInterval = Duration(seconds: 15);

  /// Maximum number of completed history entries kept across restarts.
  static const maxCompletedHistory = 50;

  late PollSchedule _schedule;
  late PollSchedule _networkCheck;
  late PollSchedule _saveRetry;
  late UploadQueueStore _store;
  late UploadStagingStore _staging;
  late WatchedFolderStore _watchedFolders;
  late StoredQueueSync _stored;
  late String _accountId;

  /// Null while not connected.
  ProcessingPoller? _poller;

  final Map<String, InstanceCancelToken> _cancelTokens = {};
  bool _sending = false;

  /// Sending was asked for while [_sending]: it may have looked at the
  /// queue or the network too early to see why, so it looks once more.
  bool _sendAgain = false;
  UploadRepository? _repository;

  /// The hashes of the files from a Watched Folder the user took out of the
  /// queue. The upload record gets them a moment after the row is gone; a
  /// sync about to queue one meanwhile sees it here.
  final Set<String> _takenOut = {};

  /// By Account id, the hashes not yet in its upload record: being written,
  /// or to be tried again because that failed. Kept across Account switches.
  final Map<String, Set<String>> _unrecorded = {};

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
    _cancelTokens.clear();
    // Another Account may still want these files.
    _takenOut.clear();
    final schedule = _schedule = ref.read(pollScheduleProvider)(
      onResume: () {
        unawaited(_poll());
        unawaited(_sendWaiting());
      },
      onDue: () => unawaited(_poll()),
    );
    _poller = repository == null
        ? null
        : ProcessingPoller(
            repository: repository,
            schedule: schedule,
            isCurrent: () => _isCurrent(repository),
            items: () => state.items,
            update: _updateProcessing,
            onChecked: _statusChecked,
          );
    final networkCheck = _networkCheck = ref.read(networkCheckScheduleProvider)(
      // [_schedule] sends on resume already.
      onResume: () {},
      onDue: () => unawaited(_sendWaiting()),
    );
    final saveRetry = _saveRetry = ref.read(saveRetryScheduleProvider)(
      onResume: () => unawaited(_retrySaving(repository)),
      onDue: () => unawaited(_retrySaving(repository)),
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
      saveRetry.dispose();
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
      _cancelTokens.clear();
    });
    _store = ref.read(uploadQueueStoreProvider);
    _staging = ref.read(uploadStagingStoreProvider);
    _watchedFolders = ref.read(watchedFolderStoreProvider);
    final stored = _stored = StoredQueueSync(
      store: _store,
      staging: _staging,
      isCurrent: () => _isCurrent(repository),
      items: () => state.items,
      isSending: _cancelTokens.containsKey,
      onTaken: _takeIn,
      onSaveFailed: (error) {
        _logSaveFailure(error);
        if (_isCurrent(repository)) _saveRetry.schedule(saveRetryInterval);
      },
    );
    // Resumes interrupted uploads and Processing Status checks too.
    if (repository != null) {
      unawaited(stored.restore());
      // Left from before a switch to another Account and back.
      unawaited(_saveUnrecorded(_accountId, _watchedFolders));
    }
    return const UploadQueueState();
  }

  /// Takes in the changes another isolate (the background run of Watched
  /// Folders) made to the stored queue, then goes on with what is left.
  Future<void> refreshFromStore() async {
    final repository = _repository;
    final stored = _stored;
    await stored.restored;
    if (!_isCurrent(repository) || repository == null) return;
    await stored.takeInStored();
    if (!_isCurrent(repository)) return;
    // The background run may have given up the send lock.
    unawaited(_sendWaiting());
  }

  /// Puts the items [taken] in from the store into the queue; then polls
  /// and sends what that calls for.
  void _takeIn(List<UploadItem> taken) {
    final byId = {for (final item in taken) item.id: item};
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
  /// yet. A failed one without a staged copy is left out, so that the sync
  /// stages it again (see [queuedWatchedItemsIn]).
  Future<Set<String>> queuedWatchedHashes() async {
    final staging = _staging;
    final store = _store;
    final accountId = _accountId;
    await _stored.restored;
    final stored = await queuedWatchedItemsIn(store, staging);
    final items = state.items;
    final lost = {for (final item in await _lostIn(items, staging)) item.id};
    // Left sending when the app was killed, and its copy is gone; or just
    // sent by the background run, which stores the outcome before it deletes
    // the copy, so the store then no longer says sending.
    final interrupted = {
      for (final item in stored)
        if (item.kind == PersistedUploadKind.sending && lost.contains(item.id))
          item.id,
    };
    if (interrupted.isNotEmpty) {
      final sending = {
        for (final item in await store.read())
          if (item.kind == PersistedUploadKind.sending) item.id,
      };
      interrupted.retainAll(sending);
    }
    return {
      for (final item in items)
        if (!lost.contains(item.id)) ?item.origin?.sha256,
      for (final item in stored)
        if (!interrupted.contains(item.id)) ?item.origin?.sha256,
      // Belong in the upload record, which the sync cannot see them in yet.
      ...?_unrecorded[accountId],
    };
  }

  /// The failed ones of [items] from a Watched Folder that have no staged
  /// copy in [staging]: only a sync can stage them again.
  static Future<List<UploadItem>> _lostIn(
    List<UploadItem> items,
    UploadStagingStore staging,
  ) async {
    final lost = <UploadItem>[];
    for (final item in items) {
      if (item.origin == null || item.stage != UploadStage.failed) continue;
      final path = item.request?.stagedPath;
      if (path == null || !await staging.exists(path)) lost.add(item);
    }
    return lost;
  }

  /// Takes the failed items without a staged copy whose file is one of
  /// [sha256s] out of the queue: the upload record of the Account
  /// [accountId] has these files, so no sync stages them again. Nothing
  /// once that Account is no longer the active one.
  Future<void> removeLostWatched(
    Set<String> sha256s, {
    required String accountId,
  }) async {
    if (!ref.mounted || ref.read(activeAccountIdProvider) != accountId) return;
    final repository = ref.read(uploadRepositoryProvider);
    // Signed out: the active Account id then says nothing.
    if (repository == null) return;
    final staging = _staging;
    await _stored.restored;
    if (!_isCurrent(repository)) return;
    await _stored.takeInStored();
    if (!_isCurrent(repository)) return;
    final lost = await _lostIn([
      for (final item in state.items)
        if (sha256s.contains(item.origin?.sha256)) item,
    ], staging);
    if (lost.isEmpty || !_isCurrent(repository)) return;
    state = state.copyWith(
      items: [
        for (final item in state.items)
          // One the user retried meanwhile stays.
          if (!lost.any((l) => identical(l, item))) item,
      ],
    );
    await _persist(repository);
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
    await _stored.restored;
    if (!_isCurrent(repository)) return false;
    if (files.any((f) => f.$2 != null)) {
      await _stored.takeInStored();
      if (!_isCurrent(repository)) return false;
    }
    // The failed items a sync found without a staged copy (see
    // [queuedWatchedHashes]): each is staged again in its place.
    final lost = {
      for (final item in state.items)
        if (item.stage == UploadStage.failed) ?item.origin?.sha256: item,
    };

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
      final old = lost[origin?.sha256];
      // The user took it out, or sends it again, since the sync looked.
      if (old == null
          ? _takenOut.contains(origin?.sha256)
          : !identical(_item(old.id), old)) {
        continue;
      }
      final id = old?.id ?? ids.newItemId();
      final createdAt = old?.createdAt ?? now;
      final oldPhase = switch (old?.phase) {
        final SendFailedPhase phase => phase,
        _ => null,
      };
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
            createdAt: createdAt,
            origin: origin,
            failedRuns: old?.failedRuns ?? 0,
            library: old == null ? libraryOf(origin) : old.library,
            phase: WaitingPhase(
              UploadRequest(
                file: staging.openStaged(staged),
                idempotencyKey: oldPhase?.idempotencyKey ?? key,
                stagedPath: staged.path,
              ),
              // An earlier attempt may have stored the file.
              afterLostAnswer: oldPhase?.afterLostAnswer ?? false,
              afterServerError: oldPhase?.afterServerError ?? false,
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
            createdAt: createdAt,
            origin: origin,
            failedRuns: old?.failedRuns ?? 0,
            library: old == null ? libraryOf(origin) : old.library,
            phase: SendFailedPhase(
              keptKey: oldPhase?.idempotencyKey,
              error: error,
              afterLostAnswer: oldPhase?.afterLostAnswer ?? false,
              afterServerError: oldPhase?.afterServerError ?? false,
            ),
          ),
        );
      }
    }

    if (!_isCurrent(repository)) {
      abandon();
      return false;
    }
    final lostById = {for (final item in lost.values) item.id: item};
    final replacing = <String, UploadItem>{};
    final appended = <UploadItem>[];
    for (final item in added) {
      final old = lostById[item.id];
      if (old == null) {
        appended.add(item);
        continue;
      }
      final current = _item(item.id);
      if (identical(current, old)) {
        replacing[item.id] = item;
        continue;
      }
      // Removed, or sent again by the user, while it was staged: that stays.
      // The copy goes too, unless the item is sent from it.
      final path = item.request?.stagedPath;
      if (path != null && current?.request?.stagedPath != path) {
        unawaited(_deleteStaged(path, from: staging));
      }
    }
    state = state.copyWith(
      items: _trimHistory([
        for (final item in state.items) replacing[item.id] ?? item,
        ...appended,
      ]),
    );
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
    if (item.origin case final origin?) _takenOut.add(origin.sha256);
    _removeFromState(item.id);
    if (stagedPath != null) {
      unawaited(_deleteStaged(stagedPath));
    }
    if (item.origin case final origin?) {
      await _recordUploaded(
        origin.sha256,
        accountId: _accountId,
        to: _watchedFolders,
      );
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
      await _stored.takeInStored();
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
    if (repository == null || !_isCurrent(repository) || !item.waiting) return;
    final cancelToken = _cancelTokens[item.id] = InstanceCancelToken();
    try {
      await _AppFileSend(
        this,
        item,
        repository: repository,
        capabilities: ref.read(capabilitiesProvider).current,
        cancelToken: cancelToken,
      ).run();
    } finally {
      // A newer build may be sending the same file with its own token.
      if (identical(_cancelTokens[item.id], cancelToken)) {
        _cancelTokens.remove(item.id);
      }
    }
  }

  /// Adds [sha256] to the upload record of the Watched Folders of the
  /// Account [accountId], kept in [to]: the file is never uploaded from one
  /// again (see [UploadItem.settled]). Tried again later when that fails.
  Future<void> _recordUploaded(
    String sha256, {
    required String accountId,
    required WatchedFolderStore to,
  }) {
    (_unrecorded[accountId] ??= {}).add(sha256);
    return _saveUnrecorded(accountId, to);
  }

  /// Adds the [_unrecorded] hashes of the Account [accountId] to its upload
  /// record in [store].
  Future<void> _saveUnrecorded(
    String accountId,
    WatchedFolderStore store,
  ) async {
    final hashes = {...?_unrecorded[accountId]};
    if (hashes.isEmpty) return;
    try {
      await store.update(
        (state) => state.copyWith(uploaded: {...state.uploaded, ...hashes}),
      );
      _unrecorded[accountId]?.removeAll(hashes);
    } on Object catch (error) {
      if (!ref.mounted) return;
      if (ref.read(activeAccountIdProvider) == accountId) {
        _saveRetry.schedule(saveRetryInterval);
      }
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

  /// Saves again what could not be saved, such as while the device storage
  /// was full. Does nothing when everything is saved.
  Future<void> _retrySaving(UploadRepository? repository) async {
    if (repository == null || !_isCurrent(repository)) return;
    await _saveUnrecorded(_accountId, _watchedFolders);
    await _persist(repository);
  }

  Future<void> _noteLibraryAvailable(
    WatchedFolderStore folders,
    String folderId,
    UploadLibrary library,
  ) async {
    try {
      await noteFolderLibrary(
        folders,
        folderId: folderId,
        library: library,
        available: true,
      );
    } on Object catch (error) {
      if (ref.mounted) {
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

  /// Checks the Processing Status of every stored Document that is still
  /// pending (see [ProcessingPoller.check]).
  Future<void> _poll() async => await _poller?.check();

  /// Goes on after a round of Processing Status checks.
  Future<void> _statusChecked({required bool ended}) {
    state = state.copyWith(items: _trimHistory(state.items));
    // Processing gave the Documents their title, tags and other metadata.
    if (ended) _documentsAdded();
    return _persist();
  }

  /// Writes the queue to the store of the current connection, unless that
  /// is no longer the one of [repository], when given.
  Future<void> _persist([UploadRepository? repository]) async {
    if (repository != null && !_isCurrent(repository)) return;
    await _stored.save();
  }

  void _logSaveFailure(Object error) {
    if (!ref.mounted) return;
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
  List<UploadItem> _trimHistory(List<UploadItem> items) =>
      trimUploadHistory(items, max: maxCompletedHistory);

  UploadItem? _item(String id) =>
      state.items.where((i) => i.id == id).firstOrNull;

  /// Moves item [id], if still queued, to the phase [change] makes of its
  /// current one.
  void _update(String id, UploadPhase Function(UploadPhase phase) change) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          item.id == id ? item.withPhase(change(item.phase)) : item,
      ],
    );
  }

  /// Puts [changed] in place of the queued item with its id, if still
  /// queued.
  void _replace(UploadItem changed) {
    state = state.copyWith(
      items: _trimHistory([
        for (final item in state.items) item.id == changed.id ? changed : item,
      ]),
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

/// How [UploadController] sends one file: it shows each step in its state at
/// once and saves behind it, without waiting. It gives up on a file the
/// user cancelled ([UploadController.cancel] cleans up after it) and on one
/// of a connection that is no longer current, which is sent again later.
class _AppFileSend extends QueuedFileSend {
  _AppFileSend(
    this._controller,
    super.item, {
    required super.repository,
    required super.capabilities,
    required InstanceCancelToken super.cancelToken,
  }) : _staging = _controller._staging,
       _accountId = _controller._accountId,
       super(folders: _controller._watchedFolders);

  final UploadController _controller;

  /// The staging of the Account the file belongs to.
  final UploadStagingStore _staging;
  final String _accountId;

  @override
  bool get canTrack => _controller._canTrack();

  @override
  bool get countsFailedRuns => false;

  @override
  bool get abandoned =>
      !_controller._isCurrent(repository) || _controller._item(item.id) == null;

  @override
  void onProgress(double share) {
    if (!_controller._isCurrent(repository)) return;
    _controller._update(
      item.id,
      (phase) => phase is SendingPhase
          ? SendingPhase(
              phase.request,
              progress: share,
              afterLostAnswer: phase.afterLostAnswer,
              afterServerError: phase.afterServerError,
            )
          : phase,
    );
  }

  @override
  UploadPhase phaseAfterError(Object error, SendFailedPhase failed) {
    final request = failed.request;
    if (request == null ||
        _controller._schedule.isForeground ||
        !answerMayBeLost(error)) {
      return failed;
    }
    // Socket dropped while backgrounded: re-queue for automatic resume when
    // the app returns to the foreground.
    return WaitingPhase(
      request,
      afterLostAnswer: true,
      afterServerError: failed.afterServerError,
    );
  }

  @override
  bool saveStarted(UploadItem sending) {
    _controller._replace(sending);
    unawaited(_controller._persist(repository));
    return true;
  }

  @override
  bool saveEnded(UploadItem done) {
    // From here on, changes of the background run are taken in again.
    _controller._cancelTokens.remove(done.id);
    _controller._replace(done);
    final phase = done.phase;
    // After a 5xx, a duplicate may be what that attempt stored.
    if (phase is ProcessingPhase ||
        phase is StoredPhase ||
        (phase is DuplicatePhase && (item.toSend?.afterServerError ?? false))) {
      _controller._documentsAdded();
    }
    if (phase is ProcessingPhase) _controller._poller?.scheduleNext();
    unawaited(_controller._persist(repository));
    return true;
  }

  @override
  void deleteStaged(String path) =>
      unawaited(_controller._deleteStaged(path, from: _staging));

  @override
  void recordUploaded(String sha256) => unawaited(
    _controller._recordUploaded(sha256, accountId: _accountId, to: folders),
  );

  /// Only the background run tells of a loss; a file the Library took lets
  /// a later one be told again.
  @override
  void noteLibrary(
    UploadOrigin origin,
    UploadLibrary library, {
    required bool available,
  }) {
    if (!available) return;
    unawaited(
      _controller._noteLibraryAvailable(folders, origin.folderId, library),
    );
  }
}

/// The upload queue's state for the current connection.
final uploadControllerProvider =
    NotifierProvider<UploadController, UploadQueueState>(UploadController.new);
