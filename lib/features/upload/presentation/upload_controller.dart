import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../documents/presentation/document_invalidation.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';
import 'upload_ids.dart';
import 'upload_item.dart';
import 'upload_item_codec.dart';

export '../data/upload_repository.dart';
export 'upload_item.dart';

/// Manages the persistent sequential upload queue: stages files on disk, sends
/// them one by one with an `Idempotency-Key`, supports per-item cancellation
/// and retries, tracks Built-in Archive Processing Status in the foreground,
/// and keeps a lightweight history of completed items across restarts.
class UploadController extends Notifier<UploadQueueState> {
  /// How often a pending Processing Status is checked.
  static const pollInterval = Duration(seconds: 3);

  /// Maximum number of completed history entries kept across restarts.
  static const maxCompletedHistory = 50;

  late PollSchedule _schedule;
  late UploadQueueStore _store;
  late UploadStagingStore _staging;
  late WatchedFolderStore _watchedFolders;
  List<PersistedUploadItem> _persisted = const [];
  final Map<String, InstanceCancelToken> _cancelTokens = {};
  bool _polling = false;
  bool _sending = false;
  Future<void>? _restoring;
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
    _polling = false;
    _cancelTokens.clear();
    final schedule = _schedule = ref.read(pollScheduleProvider)(
      onResume: () {
        unawaited(_poll());
        unawaited(_sendWaiting());
      },
      onDue: () => unawaited(_poll()),
    );
    ref.onDispose(() {
      schedule.dispose();
      for (final token in _cancelTokens.values) {
        token.cancel();
      }
      _cancelTokens.clear();
    });
    _store = ref.read(uploadQueueStoreProvider);
    _staging = ref.read(uploadStagingStoreProvider);
    _watchedFolders = ref.read(watchedFolderStoreProvider);
    _persisted = const [];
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
    _persisted = stored;
    if (stored.isEmpty) return;

    final restored = <UploadItem>[];
    for (final entry in stored) {
      final path = entry.stagedPath;
      final stagedExists = path != null && await staging.exists(path);
      if (!_isCurrent(repository)) return;
      restored.add(
        restoreUploadItem(entry, staging: staging, stagedExists: stagedExists),
      );
    }

    if (!_isCurrent(repository)) return;
    final existingIds = {for (final item in state.items) item.id};
    state = state.copyWith(
      items: [
        ...state.items,
        for (final item in restored)
          if (!existingIds.contains(item.id)) item,
      ],
    );
    unawaited(_poll());
    unawaited(_sendWaiting());
  }

  /// The SHA-256 of every file from a Watched Folder that is in the queue
  /// and not on the Instance yet (waiting, sending or failed), once the
  /// queue kept from the last start is restored.
  Future<Set<String>> queuedWatchedHashes() async {
    await _restoring;
    return {
      for (final item in state.items)
        if (item.origin case final origin? when !item.reachedInstance)
          origin.sha256,
    };
  }

  /// Stages [files] into app-owned storage, appends them to the queue, and
  /// starts sending immediately.
  Future<void> enqueue(List<UploadFile> files) =>
      _enqueue([for (final file in files) (file, null)]);

  /// Like [enqueue], for files found in a Watched Folder, each with its
  /// origin.
  Future<void> enqueueFromWatchedFolders(
    List<(UploadFile, UploadOrigin)> files,
  ) => _enqueue(files);

  Future<void> _enqueue(List<(UploadFile, UploadOrigin?)> files) async {
    if (files.isEmpty) return;
    // An Account switch while staging must not add these files to the next
    // Account (see [_isCurrent]).
    final repository = _repository;
    final staging = _staging;
    await _restoring;
    if (!_isCurrent(repository)) return;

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
          return;
        }
        added.add(
          UploadItem(
            id: id,
            fileName: file.name,
            createdAt: now,
            origin: origin,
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
          return;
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
            phase: SendFailedPhase(error: error),
          ),
        );
      }
    }

    if (!_isCurrent(repository)) {
      abandon();
      return;
    }
    if (added.isEmpty) return;
    state = state.copyWith(items: _trimHistory([...state.items, ...added]));
    unawaited(_persist());
    unawaited(_sendWaiting());
  }

  /// Cancels a waiting or currently uploading item and deletes its staged file.
  Future<void> cancel(String id) async {
    final item = _item(id);
    if (item == null || !item.canCancel) return;
    _cancelTokens.remove(id)?.cancel();
    final stagedPath = item.request?.stagedPath;
    _removeFromState(id);
    if (stagedPath != null) {
      unawaited(_deleteStaged(stagedPath));
    }
    await _persist();
  }

  /// Removes a non-active item (failed, rejected, completed, etc.) from the
  /// queue and deletes any staged file still on disk.
  Future<void> remove(String id) async {
    final item = _item(id);
    if (item == null || !item.canRemove) return;
    final stagedPath = item.request?.stagedPath;
    _removeFromState(id);
    if (stagedPath != null) {
      unawaited(_deleteStaged(stagedPath));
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
    SendFailedPhase(:final request?, :final error, :final afterLostAnswer) =>
      WaitingPhase(
        request,
        afterLostAnswer: afterLostAnswer || _answerMayBeLost(error),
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

  /// The attempt that failed with [error] got no answer, so it may have
  /// stored the file. An answer from the Instance (any HTTP status) means
  /// it did not.
  static bool _answerMayBeLost(Object? error) => switch (error) {
    null => false,
    UnreachableError() || TimeoutError() => true,
    InstanceError() => false,
    _ => true,
  };

  Future<void> _sendWaiting() async {
    if (_sending) return;
    final repository = _repository;
    _sending = true;
    try {
      while (_isCurrent(repository) && _schedule.isForeground) {
        final next = state.items.where((i) => i.waiting).firstOrNull;
        if (next == null) break;
        await _send(next);
      }
    } finally {
      // A newer build resets the flag and may be sending already.
      if (_isCurrent(repository)) _sending = false;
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
    final WaitingPhase(:request, :afterLostAnswer) = phase;

    final cancelToken = InstanceCancelToken();
    _cancelTokens[item.id] = cancelToken;
    _update(
      item.id,
      (_) => SendingPhase(request, afterLostAnswer: afterLostAnswer),
    );
    unawaited(_persist(repository));

    try {
      var result = await repository.upload(
        request.file,
        idempotencyKey: request.idempotencyKey,
        afterLostAnswer: afterLostAnswer,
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
                  )
                : phase,
          );
        },
      );
      _cancelTokens.remove(item.id);
      if (!_isCurrent(repository) || _item(item.id) == null) return;

      // The lost attempt stored the file: the Instance names it as a
      // duplicate of itself. Followed like any stored file.
      if (afterLostAnswer) {
        if (result case UploadDuplicate(:final documentId?)) {
          result = UploadStored(documentId);
        }
      }

      final phase = switch (result) {
        UploadStored(:final target) when _canTrack() => ProcessingPhase(target),
        UploadStored(:final documentId) => StoredPhase(documentId),
        UploadDuplicate(:final documentId) => DuplicatePhase(documentId),
        UploadRejected(:final reason) => RejectedPhase(reason),
        UploadFailed(:final reason) => SendFailedPhase(
          request: request,
          reason: reason,
          afterLostAnswer: afterLostAnswer,
        ),
        UploadForwarded(:final target?) when _canTrack() => ProcessingPhase(
          target,
        ),
        UploadForwarded() => const ForwardedPhase(),
      };
      _update(item.id, (_) => phase);
      if (item.origin case final origin?
          when item.withPhase(phase).reachedInstance) {
        unawaited(_recordUploaded(origin.sha256));
      }
      if (phase is! SendFailedPhase && request.stagedPath != null) {
        unawaited(_deleteStaged(request.stagedPath!));
      }
      state = state.copyWith(items: _trimHistory(state.items));
      if (phase is ProcessingPhase || phase is StoredPhase) _documentsAdded();
      if (phase is ProcessingPhase) _schedulePoll();
      unawaited(_persist(repository));
    } on InstanceRequestCancelled {
      _cancelTokens.remove(item.id);
      // Item was already removed by cancel().
    } on Object catch (error) {
      _cancelTokens.remove(item.id);
      if (!_isCurrent(repository) || _item(item.id) == null) return;
      final lostAnswer = _answerMayBeLost(error);
      _update(
        item.id,
        (_) => !_schedule.isForeground && lostAnswer
            // Socket dropped while backgrounded: re-queue for automatic
            // resume when the app returns to the foreground.
            ? WaitingPhase(request, afterLostAnswer: true)
            : SendFailedPhase(
                request: request,
                error: error,
                afterLostAnswer: afterLostAnswer || lostAnswer,
              ),
      );
      unawaited(_persist(repository));
    }
  }

  /// Adds [sha256] to the upload record of the Account's Watched Folders:
  /// the file is never uploaded from one again.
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

  /// Refreshes the views showing Documents, which now hold a new one or
  /// its processed metadata.
  void _documentsAdded() =>
      ref.read(documentInvalidationProvider).documentsAdded();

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
  Future<void> _persist([UploadRepository? repository]) async {
    final current = repository ?? _repository;
    final store = _store;
    await _restoring;
    if (!_isCurrent(current) || !identical(store, _store)) return;
    final snapshot = [for (final item in state.items) persistUploadItem(item)];
    if (listEquals(snapshot, _persisted)) return;
    try {
      await store.write(snapshot);
      if (_isCurrent(current)) _persisted = snapshot;
    } on Object catch (error) {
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
  void _update(String id, UploadPhase Function(UploadPhase phase) change) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          item.id == id ? item.withPhase(change(item.phase)) : item,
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
