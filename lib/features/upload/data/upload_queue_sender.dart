import '../../../core/background/app_locks.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../presentation/upload_item.dart';
import '../presentation/upload_item_codec.dart';
import 'upload_repository.dart';

/// How far a [UploadQueueSender] got: [sent] of [total] files, and the
/// share of the file being sent now.
class UploadSendProgress {
  const UploadSendProgress({
    required this.sent,
    required this.total,
    this.current = 0,
  });

  final int sent;
  final int total;

  /// The share of the current file sent so far, from 0 to 1.
  final double current;

  /// The share of all files sent, from 0 to 1.
  double get fraction => total == 0 ? 1 : (sent + current) / total;
}

/// A file from a Watched Folder that failed in
/// [UploadItem.failedRunsToNotify] background runs in a row.
typedef FailingUpload = ({String fileName, String folderName});

/// What one [UploadQueueSender.send] did.
class UploadSendResult {
  const UploadSendResult({
    this.sent = 0,
    this.failed = 0,
    this.left = 0,
    this.busy = false,
    this.failing = const [],
  });

  /// Files the Instance took (stored, handed on or already there).
  final int sent;

  /// Files that failed or the Instance refused: each shows its row in
  /// the app, a failed one with "Try again".
  final int failed;

  /// Files still waiting when the time ran out.
  final int left;

  /// The app was sending the queue itself, so nothing was sent.
  final bool busy;

  /// The files that have now failed in [UploadItem.failedRunsToNotify]
  /// runs in a row: the user is told about them once.
  final List<FailingUpload> failing;
}

/// Sends one Account's saved upload queue without the app's UI: the
/// background run of Watched Folders uses it while the app is closed.
///
/// It works on the queue the app shows ([UploadQueueStore]): it holds the
/// Account's send lock ([uploadSendLock]), so the app never sends at the
/// same time, writes each item's phase with [UploadQueueStore.merge], and
/// tells the app through [QueueChangeSignal]. A failed file stays in the
/// queue with its staged copy, so the app offers to try it again; one from
/// a Watched Folder is also sent again by the next run, which counts the
/// runs it failed in ([UploadItem.failedRuns]). A file the Instance holds
/// or rejected enters the upload record ([UploadItem.settled]).
///
/// Plain Dart, so tests run it like the background run does.
class UploadQueueSender {
  UploadQueueSender({
    required this._accountId,
    required this._queue,
    required this._staging,
    required this._watchedFolders,
    required this._repository,
    required this._locks,
    required this._signal,
    required this._now,
  });

  final String _accountId;
  final UploadQueueStore _queue;
  final UploadStagingStore _staging;
  final WatchedFolderStore _watchedFolders;
  final UploadRepository _repository;
  final AppLocks _locks;
  final QueueChangeSignal _signal;
  final DateTime Function() _now;

  /// The ids of the files waiting to be sent, left sending by a run that
  /// ended early, or from a Watched Folder and failed. On a [metered]
  /// network, files from a Watched Folder that waits for an unmetered one
  /// are left out.
  Future<List<String>> waiting({required bool metered}) async {
    final allowed = await _foldersAllowingMetered();
    return [
      for (final item in await _queue.read())
        if (_sendable(item) && (!metered || _allowsMetered(item, allowed)))
          item.id,
    ];
  }

  /// Sends the files [waiting] gives, one after another, until none is
  /// left or [deadline] passed; a file started is sent to its end.
  /// [canTrack] says whether the Processing Status of a stored file can be
  /// followed (see `Capabilities.canTrackProcessing`).
  Future<UploadSendResult> send({
    required bool metered,
    required bool canTrack,
    DateTime? deadline,
    void Function(UploadSendProgress progress)? onProgress,
  }) async {
    final lease = await _locks.tryHold(uploadSendLock(_accountId));
    if (lease == null) return const UploadSendResult(busy: true);
    try {
      final ids = await waiting(metered: metered);
      var sent = 0;
      var failed = 0;
      final failing = <FailingUpload>[];
      for (final (index, id) in ids.indexed) {
        if (deadline != null && !_now().isBefore(deadline)) {
          return UploadSendResult(
            sent: sent,
            failed: failed,
            left: ids.length - index,
            failing: failing,
          );
        }
        await lease.keepAlive();
        onProgress?.call(UploadSendProgress(sent: index, total: ids.length));
        final outcome = await _sendOne(
          id,
          canTrack: canTrack,
          onProgress: (share) => onProgress?.call(
            UploadSendProgress(sent: index, total: ids.length, current: share),
          ),
          onFailing: failing.add,
        );
        switch (outcome) {
          case _SendOutcome.sent:
            sent++;
          case _SendOutcome.failed:
            failed++;
          case _SendOutcome.skipped:
        }
      }
      onProgress?.call(UploadSendProgress(sent: ids.length, total: ids.length));
      return UploadSendResult(sent: sent, failed: failed, failing: failing);
    } finally {
      await lease.release();
      // The app may have files to send that waited for the lock.
      _signal.notify(_accountId);
    }
  }

  /// Sends the stored item [id].
  Future<_SendOutcome> _sendOne(
    String id, {
    required bool canTrack,
    required void Function(double share) onProgress,
    required void Function(FailingUpload upload) onFailing,
  }) async {
    final stored = (await _queue.read()).where((i) => i.id == id).firstOrNull;
    if (stored == null || !_sendable(stored)) return _SendOutcome.skipped;
    final path = stored.stagedPath;
    final item = restoreUploadItem(
      stored,
      staging: _staging,
      stagedExists: path != null && await _staging.exists(path),
    );
    final (request, afterLostAnswer) = switch (item.phase) {
      WaitingPhase(:final request, :final afterLostAnswer) ||
      SendFailedPhase(
        request: final request?,
        :final afterLostAnswer,
      ) => (request, afterLostAnswer),
      _ => (null, false),
    };
    if (request == null) {
      // The staged copy is gone: the restored item says so, and is not
      // sent again.
      await _write(item, onlyStored: true);
      return _SendOutcome.skipped;
    }

    if (!await _write(
      item.withPhase(SendingPhase(request, afterLostAnswer: afterLostAnswer)),
      onlyStored: true,
    )) {
      return _SendOutcome.skipped;
    }

    UploadPhase next;
    try {
      final result = await _repository.upload(
        request.file,
        idempotencyKey: request.idempotencyKey,
        afterLostAnswer: afterLostAnswer,
        onProgress: onProgress,
      );
      next = phaseAfterUpload(
        result,
        request,
        afterLostAnswer: afterLostAnswer,
        canTrack: canTrack,
      );
    } on Object catch (error) {
      next = SendFailedPhase(
        request: request,
        error: error,
        afterLostAnswer: afterLostAnswer || answerMayBeLost(error),
      );
    }

    // A failed run adds one to the count; a sent file starts over.
    final done = item
        .withPhase(next)
        .withFailedRuns(
          next is SendFailedPhase && item.origin != null
              ? item.failedRuns + 1
              : 0,
        );
    final kept = await _write(done, onlyStored: true);
    if (next is! SendFailedPhase || !kept) {
      await _deleteStaged(request.stagedPath);
    }
    if (done.origin case final origin? when done.settled) {
      await _watchedFolders.update(
        (state) => state.copyWith(uploaded: {...state.uploaded, origin.sha256}),
      );
    }
    if (done.origin case final origin?
        when kept && done.failedRuns == UploadItem.failedRunsToNotify) {
      onFailing((fileName: done.fileName, folderName: origin.folderName));
    }
    return done.reachedInstance ? _SendOutcome.sent : _SendOutcome.failed;
  }

  /// Writes [item] to the queue and tells the app; false when the user
  /// removed it meanwhile and [onlyStored] kept it out.
  Future<bool> _write(UploadItem item, {bool onlyStored = false}) async {
    final persisted = persistUploadItem(item);
    final queue = await _queue.merge(
      changed: [persisted],
      onlyStored: onlyStored,
    );
    _signal.notify(_accountId);
    return queue.any((i) => i.id == item.id);
  }

  Future<void> _deleteStaged(String? path) async {
    if (path == null) return;
    try {
      await _staging.delete(path);
    } on Object {
      // Left for the next start's clean-up.
    }
  }

  Future<Set<String>> _foldersAllowingMetered() async => {
    for (final folder in (await _watchedFolders.read()).folders)
      if (folder.allowMetered) folder.id,
  };

  static bool _sendable(PersistedUploadItem item) => switch (item.kind) {
    PersistedUploadKind.waiting || PersistedUploadKind.sending => true,
    // Sent again from its staged copy.
    PersistedUploadKind.failed =>
      item.origin != null && item.stagedPath != null,
    _ => false,
  };

  static bool _allowsMetered(PersistedUploadItem item, Set<String> allowed) =>
      switch (item.origin) {
        null => true,
        final origin => allowed.contains(origin.folderId),
      };
}

/// What became of one file [UploadQueueSender] took on.
enum _SendOutcome {
  /// The Instance took it.
  sent,

  /// It failed, or the Instance refused it.
  failed,

  /// The user removed it meanwhile, or it can no longer be sent.
  skipped,
}
