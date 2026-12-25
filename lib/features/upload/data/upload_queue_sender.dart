import '../../../core/background/app_locks.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import 'library_upload.dart';
import 'queued_file_send.dart';
import 'upload_item.dart';
import 'upload_item_codec.dart';
import 'upload_network_rule.dart';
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

/// A Watched Folder whose own upload Library is no longer available
/// (deleted, or no write access), so its files now go to the Instance's
/// default Library.
typedef UnavailableFolderLibrary = ({
  String folderId,
  String folderName,
  String libraryName,
});

/// What one [UploadQueueSender.send] did.
class UploadSendResult {
  const UploadSendResult({
    this.sent = 0,
    this.failed = 0,
    this.left = 0,
    this.busy = false,
    this.failing = const [],
    this.unavailableLibraries = const [],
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

  /// The Watched Folders whose own upload Library has now been found no
  /// longer available: the user is told about each once.
  final List<UnavailableFolderLibrary> unavailableLibraries;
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
    required this._isMetered,
    required this._wait,
    this._guard,
  });

  final String _accountId;

  /// Keeps the queue from being written, and so from being sent, once the
  /// Account is signed out (throws [AccountSignedOut]).
  final AccountDataGuard? _guard;
  final UploadQueueStore _queue;
  final UploadStagingStore _staging;
  final WatchedFolderStore _watchedFolders;
  final UploadRepository _repository;
  final AppLocks _locks;
  final QueueChangeSignal _signal;
  final DateTime Function() _now;

  /// Whether the network the device is on now is metered. Asked again
  /// before each file: the device may leave Wi-Fi during a run.
  final Future<bool> Function() _isMetered;

  /// Waits before the network is checked again.
  final Future<void> Function(Duration duration) _wait;

  /// How often, and how many times in a row, [send] checks the network
  /// again once only files held for an unmetered one are left. Wi-Fi may
  /// be gone for a moment only, such as between two access points.
  static const networkCheckEvery = Duration(seconds: 5);
  static const networkChecksWhenHeld = 3;

  /// The ids of the files waiting to be sent, left sending by a run that
  /// ended early, or from a Watched Folder and failed. While the network is
  /// metered, files from a Watched Folder that waits for an unmetered one
  /// are left out ([UploadNetworkRule]).
  Future<List<String>> waiting() async => (await _pending()).allowed;

  /// The ids of the files to be sent: those [allowed] on the network the
  /// device is on now, and those [held] for an unmetered one.
  Future<({List<String> allowed, List<String> held})> _pending() async {
    final rule = await UploadNetworkRule.read(
      _watchedFolders,
      metered: await _isMetered(),
    );
    final allowed = <String>[];
    final held = <String>[];
    for (final item in await _queue.read()) {
      if (!_sendable(item)) continue;
      (rule.allows(item.origin) ? allowed : held).add(item.id);
    }
    return (allowed: allowed, held: held);
  }

  /// Sends the files [waiting] gives, one after another, until none is
  /// left or [deadline] passed; a file started is sent to its end. A file
  /// held back because the network turned metered on the way is sent once it
  /// is unmetered again; when that takes longer than a few checks
  /// ([networkChecksWhenHeld]) with nothing else to send, it stays in the
  /// queue as it is.
  /// [canTrack] says whether the Processing Status of a stored file can be
  /// followed (see `Capabilities.canTrackProcessing`). Each file goes to
  /// the upload Library kept on it, checked against [capabilities] (see
  /// [uploadToLibrary]).
  Future<UploadSendResult> send({
    required bool canTrack,
    Capabilities? capabilities,
    DateTime? deadline,
    void Function(UploadSendProgress progress)? onProgress,
  }) async {
    final lease = await _locks.tryHold(uploadSendLock(_accountId));
    if (lease == null) return const UploadSendResult(busy: true);
    try {
      // The files still to be sent, in the order of the queue.
      final left = (await waiting()).toSet();
      var done = 0;
      var sent = 0;
      var failed = 0;
      var networkChecks = 0;
      final failing = <FailingUpload>[];
      final unavailable = <UnavailableFolderLibrary>[];
      while (left.isNotEmpty) {
        // Asked before each file: the network may have changed.
        final (:allowed, :held) = await _pending();
        final sendable = left.intersection(allowed.toSet());
        final waitingForNetwork = left.intersection(held.toSet());
        if (sendable.isEmpty) {
          if (waitingForNetwork.isEmpty ||
              networkChecks == networkChecksWhenHeld ||
              (deadline != null &&
                  !_now().add(networkCheckEvery).isBefore(deadline))) {
            break;
          }
          networkChecks++;
          await _wait(networkCheckEvery);
          continue;
        }
        networkChecks = 0;
        if (deadline != null && !_now().isBefore(deadline)) {
          return UploadSendResult(
            sent: sent,
            failed: failed,
            left: sendable.length + waitingForNetwork.length,
            failing: failing,
            unavailableLibraries: unavailable,
          );
        }
        final id = sendable.first;
        left.remove(id);
        // Files held back now are not counted.
        final before = done;
        final total = done + sendable.length;
        onProgress?.call(UploadSendProgress(sent: before, total: total));
        final outcome = await _sendOne(
          id,
          canTrack: canTrack,
          capabilities: capabilities,
          onProgress: (share) => onProgress?.call(
            UploadSendProgress(sent: before, total: total, current: share),
          ),
          onFailing: failing.add,
          onLibraryUnavailable: unavailable.add,
        );
        switch (outcome) {
          case _SendOutcome.sent:
            sent++;
          case _SendOutcome.failed:
            failed++;
          case _SendOutcome.skipped:
        }
        done++;
      }
      if (done > 0) {
        onProgress?.call(UploadSendProgress(sent: done, total: done));
      }
      return UploadSendResult(
        sent: sent,
        failed: failed,
        failing: failing,
        unavailableLibraries: unavailable,
      );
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
    required Capabilities? capabilities,
    required void Function(double share) onProgress,
    required void Function(FailingUpload upload) onFailing,
    required void Function(UnavailableFolderLibrary folder)
    onLibraryUnavailable,
  }) async {
    final stored = (await _queue.read()).where((i) => i.id == id).firstOrNull;
    if (stored == null || !_sendable(stored)) return _SendOutcome.skipped;
    final path = stored.stagedPath;
    final item = restoreUploadItem(
      stored,
      staging: _staging,
      stagedExists: path != null && await _staging.exists(path),
    );
    if (item.toSend == null) {
      // The staged copy is gone: the restored item says so, and is not
      // sent again.
      await _write(item);
      return _SendOutcome.skipped;
    }
    final done = await _BackgroundFileSend(
      this,
      item,
      capabilities: capabilities,
      canTrack: canTrack,
      reportProgress: onProgress,
      onFailing: onFailing,
      onLibraryUnavailable: onLibraryUnavailable,
    ).run();
    if (done == null) return _SendOutcome.skipped;
    return done.reachedInstance ? _SendOutcome.sent : _SendOutcome.failed;
  }

  /// Counts a run in which the Instance could not be reached as a failed
  /// run of every file from a Watched Folder that [waiting] gives; the
  /// files stay as they are. Returns those that have now failed in
  /// [UploadItem.failedRunsToNotify] runs in a row. Nothing while the app
  /// sends the queue itself.
  Future<List<FailingUpload>> countUnreachable() async {
    final lease = await _locks.tryHold(uploadSendLock(_accountId));
    if (lease == null) return const [];
    try {
      final ids = (await waiting()).toSet();
      final changed = [
        for (final item in await _queue.read())
          if (ids.contains(item.id) && item.origin != null)
            item.withFailedRuns(item.failedRuns + 1),
      ];
      if (changed.isEmpty) return const [];
      await guardedMerge(_queue, _guard, changed: changed, onlyStored: true);
      _signal.notify(_accountId);
      final failing = <FailingUpload>[];
      for (final item in changed) {
        if (item.failedRuns == UploadItem.failedRunsToNotify) {
          failing.add((
            fileName: item.fileName,
            folderName: item.origin!.folderName,
          ));
        }
      }
      return failing;
    } finally {
      await lease.release();
    }
  }

  /// Writes [item] to the queue and tells the app; false when the user
  /// removed it meanwhile: it is not added again.
  Future<bool> _write(UploadItem item) async {
    final persisted = persistUploadItem(item);
    final queue = await guardedMerge(
      _queue,
      _guard,
      changed: [persisted],
      onlyStored: true,
    );
    _signal.notify(_accountId);
    return queue.any((i) => i.id == item.id);
  }

  static bool _sendable(PersistedUploadItem item) => switch (item.kind) {
    PersistedUploadKind.waiting || PersistedUploadKind.sending => true,
    // Sent again from its staged copy.
    PersistedUploadKind.failed =>
      item.origin != null && item.stagedPath != null,
    _ => false,
  };
}

/// How [UploadQueueSender] sends one file: it writes to the stored queue and
/// waits for each step, counts failed runs, and tells of a file that keeps
/// failing and of a Watched Folder's Library that is gone.
///
/// A file the user removed while it was sent still enters the upload
/// record.
class _BackgroundFileSend extends QueuedFileSend {
  _BackgroundFileSend(
    this._sender,
    super.item, {
    required super.capabilities,
    required this.canTrack,
    required this.reportProgress,
    required this.onFailing,
    required this.onLibraryUnavailable,
  }) : super(repository: _sender._repository, folders: _sender._watchedFolders);

  final UploadQueueSender _sender;
  final void Function(double share) reportProgress;
  final void Function(FailingUpload upload) onFailing;
  final void Function(UnavailableFolderLibrary folder) onLibraryUnavailable;

  @override
  final bool canTrack;

  @override
  bool get countsFailedRuns => true;

  @override
  void onProgress(double share) => reportProgress(share);

  @override
  Future<bool> saveStarted(UploadItem sending) => _sender._write(sending);

  @override
  Future<bool> saveEnded(UploadItem done) async {
    final kept = await _sender._write(done);
    if (done.origin case final origin?
        when kept && done.failedRuns == UploadItem.failedRunsToNotify) {
      onFailing((fileName: done.fileName, folderName: origin.folderName));
    }
    return kept;
  }

  @override
  Future<void> deleteStaged(String path) async {
    try {
      await _sender._staging.delete(path);
    } on Object {
      // Left for the next start's clean-up.
    }
  }

  @override
  Future<void> recordUploaded(String sha256) => folders.update(
    (state) => state.copyWith(uploaded: {...state.uploaded, sha256}),
  );

  /// Keeps on the Watched Folder whether its own upload Library still takes
  /// its files (see [noteFolderLibrary]): the first file that went to the
  /// default Library in its place is told, once; a file the Library took
  /// lets a later loss be told again.
  @override
  Future<void> noteLibrary(
    UploadOrigin origin,
    UploadLibrary library, {
    required bool available,
  }) async {
    final told = await noteFolderLibrary(
      folders,
      folderId: origin.folderId,
      library: library,
      available: available,
    );
    if (told != null) {
      onLibraryUnavailable((
        folderId: origin.folderId,
        folderName: told,
        libraryName: library.name,
      ));
    }
  }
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
