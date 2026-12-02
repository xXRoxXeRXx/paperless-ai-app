import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../data/upload_repository.dart';
import 'poll_schedule.dart';
import 'upload_item.dart';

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

  final _random = Random.secure();
  late PollSchedule _schedule;
  late UploadQueueStore _store;
  late UploadStagingStore _staging;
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
    // A new connection starts with a fresh controller instance and restores
    // whatever belongs to the connected Instance.
    final repository = _repository = ref.watch(uploadRepositoryProvider);
    _sending = false;
    _cancelTokens.clear();
    final schedule = _schedule = PollSchedule(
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
        UploadItem.fromPersisted(
          entry,
          staging: staging,
          stagedExists: stagedExists,
        ),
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

  /// Stages [files] into app-owned storage, appends them to the queue, and
  /// starts sending immediately.
  Future<void> enqueue(List<UploadFile> files) async {
    if (files.isEmpty) return;
    // An Account switch while staging must not add these files to the next
    // Account (see [_isCurrent]).
    final repository = _repository;
    final staging = _staging;
    await _restoring;
    if (!_isCurrent(repository)) return;

    final now = ref.read(nowProvider)();
    final added = <UploadItem>[];
    for (final file in files) {
      final id = _newId();
      final key = _newKey();
      try {
        final staged = await staging.stage(id, file);
        if (!_isCurrent(repository)) {
          unawaited(staging.delete(staged.path));
          return;
        }
        added.add(
          UploadItem.toSend(
            id: id,
            createdAt: now,
            request: UploadRequest(
              file: staging.openStaged(staged),
              idempotencyKey: key,
              stagedPath: staged.path,
            ),
          ),
        );
      } on Object catch (error) {
        if (!_isCurrent(repository)) return;
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to stage upload file',
                detail: '$error',
              ),
        );
        added.add(
          UploadItem(id: id, fileName: file.name, createdAt: now, error: error),
        );
      }
    }

    if (added.isEmpty || !_isCurrent(repository)) return;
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
      nextItems.add(_resetForRetry(item));
    }
    if (!hasUploadToSend && !hasStatusToPoll) return;
    state = state.copyWith(items: nextItems);
    unawaited(_persist());
    if (hasStatusToPoll) unawaited(_poll());
    if (hasUploadToSend) await _sendWaiting();
  }

  static UploadItem _resetForRetry(UploadItem item) {
    if (item.stage == UploadStage.statusUnknown) {
      return item.copyWith(checkFailures: 0);
    }
    return item.copyWith(
      progress: 0,
      result: null,
      error: null,
      persistedFailed: false,
      persistedError: null,
      afterLostAnswer: item.afterLostAnswer || _answerMayBeLost(item.error),
    );
  }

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
    _sending = true;
    try {
      while (ref.mounted && _schedule.isForeground) {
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

    final cancelToken = InstanceCancelToken();
    _cancelTokens[item.id] = cancelToken;
    _update(item.id, (i) => i.copyWith(sending: true, progress: 0));
    unawaited(_persist());

    try {
      var result = await repository.upload(
        request.file,
        idempotencyKey: request.idempotencyKey,
        cancelToken: cancelToken,
        onProgress: (sent) {
          if (ref.mounted && _item(item.id) != null) {
            _update(item.id, (i) => i.copyWith(progress: sent));
          }
        },
      );
      _cancelTokens.remove(item.id);
      if (!ref.mounted || _item(item.id) == null) return;

      // The lost attempt stored the file: the Instance names it as a
      // duplicate of itself. Followed like any stored file.
      if (item.afterLostAnswer) {
        if (result case UploadDuplicate(:final documentId?)) {
          result = UploadStored(documentId);
        }
      }

      final keepFile = result is UploadFailed;
      final track = result is UploadStored && _canTrack();
      _update(
        item.id,
        (i) => i.copyWith(
          request: keepFile ? i.request : null,
          sending: false,
          progress: 1,
          result: result,
          tracking: track,
        ),
      );
      if (!keepFile && request.stagedPath != null) {
        unawaited(_deleteStaged(request.stagedPath!));
      }
      state = state.copyWith(items: _trimHistory(state.items));
      if (track) _schedulePoll();
      unawaited(_persist());
    } on InstanceRequestCancelled {
      _cancelTokens.remove(item.id);
      // Item was already removed by cancel().
    } on Object catch (error) {
      _cancelTokens.remove(item.id);
      if (!ref.mounted || _item(item.id) == null) return;
      final lostAnswer = _answerMayBeLost(error);
      if (!_schedule.isForeground && lostAnswer) {
        // Socket dropped while backgrounded: re-queue for automatic resume
        // when the app returns to the foreground.
        _update(
          item.id,
          (i) => i.copyWith(sending: false, progress: 0, afterLostAnswer: true),
        );
      } else {
        _update(
          item.id,
          (i) => i.copyWith(
            sending: false,
            error: error,
            afterLostAnswer: i.afterLostAnswer || lostAnswer,
          ),
        );
      }
      unawaited(_persist());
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
          if (_item(item.id) != null) {
            _update(
              item.id,
              (i) => i.copyWith(status: status, checkFailures: 0),
            );
          }
        } on InstanceError catch (error) {
          if (!ref.mounted) return;
          if (_item(item.id) != null) {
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
      }
    } finally {
      _polling = false;
    }
    if (!ref.mounted) return;
    state = state.copyWith(items: _trimHistory(state.items));
    _schedulePoll();
    await _persist();
  }

  Future<void> _persist() async {
    await _restoring;
    if (!ref.mounted) return;
    final snapshot = [for (final item in state.items) item.toPersisted()];
    if (listEquals(snapshot, _persisted)) return;
    try {
      await _store.write(snapshot);
      _persisted = snapshot;
    } on Object catch (error) {
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to persist upload queue',
                detail: '$error',
              ),
        );
      }
    }
  }

  Future<void> _deleteStaged(String path) async {
    try {
      await _staging.delete(path);
    } on Object catch (error) {
      if (ref.mounted) {
        unawaited(
          ref
              .read(appLoggerProvider)
              .warning(
                'upload',
                'Failed to delete staged upload file',
                detail: '$error',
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

  void _update(String id, UploadItem Function(UploadItem) change) {
    state = state.copyWith(
      items: [
        for (final item in state.items) item.id == id ? change(item) : item,
      ],
    );
  }

  void _removeFromState(String id) {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.id != id) item,
      ],
    );
  }

  String _newId() => _randomHex(12);

  String _newKey() => _randomHex(16);

  String _randomHex(int bytes) => [
    for (var i = 0; i < bytes; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// The upload queue's state for the current connection.
final uploadControllerProvider =
    NotifierProvider<UploadController, UploadQueueState>(UploadController.new);
