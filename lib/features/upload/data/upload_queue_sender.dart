import '../../../core/background/app_locks.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../presentation/upload_item.dart';
import '../presentation/upload_item_codec.dart';
import 'device_tag_upload.dart';
import 'library_upload.dart';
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
  /// followed (see `Capabilities.canTrackProcessing`). Each file goes to
  /// the upload Library kept on it, checked against [capabilities] (see
  /// [uploadToLibrary]).
  Future<UploadSendResult> send({
    required bool metered,
    required bool canTrack,
    Capabilities? capabilities,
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
      final unavailable = <UnavailableFolderLibrary>[];
      for (final (index, id) in ids.indexed) {
        if (deadline != null && !_now().isBefore(deadline)) {
          return UploadSendResult(
            sent: sent,
            failed: failed,
            left: ids.length - index,
            failing: failing,
            unavailableLibraries: unavailable,
          );
        }
        onProgress?.call(UploadSendProgress(sent: index, total: ids.length));
        final outcome = await _sendOne(
          id,
          canTrack: canTrack,
          capabilities: capabilities,
          onProgress: (share) => onProgress?.call(
            UploadSendProgress(sent: index, total: ids.length, current: share),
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
      }
      onProgress?.call(UploadSendProgress(sent: ids.length, total: ids.length));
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
    final toSend = item.toSend;
    if (toSend == null) {
      // The staged copy is gone: the restored item says so, and is not
      // sent again.
      await _write(item, onlyStored: true);
      return _SendOutcome.skipped;
    }
    final (:request, :afterLostAnswer) = toSend;

    if (!await _write(
      item.withPhase(SendingPhase(request, afterLostAnswer: afterLostAnswer)),
      onlyStored: true,
    )) {
      return _SendOutcome.skipped;
    }

    UploadPhase next;
    bool? sentToDefault;
    try {
      final (:result, sentToDefault: toDefault) = await uploadToLibrary(
        (libraryId) => uploadWithDeviceTag(
          _repository,
          request.file,
          origin: item.origin,
          folders: _watchedFolders,
          idempotencyKey: request.idempotencyKey,
          afterLostAnswer: afterLostAnswer,
          libraryId: libraryId,
          onProgress: onProgress,
        ),
        library: item.library,
        capabilities: capabilities,
      );
      sentToDefault = toDefault;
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
    final done = item.withPhase(
      next,
      failedRuns: next is SendFailedPhase && item.origin != null
          ? item.failedRuns + 1
          : 0,
      sentToDefaultLibrary: sentToDefault,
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
    if (kept) _countFailing(done, onFailing);
    if (sentToDefault != null) {
      await _noteFolderLibrary(
        done,
        sentToDefault: sentToDefault,
        onUnavailable: onLibraryUnavailable,
      );
    }
    return done.reachedInstance ? _SendOutcome.sent : _SendOutcome.failed;
  }

  /// Counts a run in which the Instance could not be reached as a failed
  /// run of every file from a Watched Folder that [waiting] gives; the
  /// files stay as they are. Returns those that have now failed in
  /// [UploadItem.failedRunsToNotify] runs in a row. Nothing while the app
  /// sends the queue itself.
  Future<List<FailingUpload>> countUnreachable({required bool metered}) async {
    final lease = await _locks.tryHold(uploadSendLock(_accountId));
    if (lease == null) return const [];
    try {
      final ids = (await waiting(metered: metered)).toSet();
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

  /// Keeps on the Watched Folder [item] came from whether the folder's own
  /// upload Library, which [item] was queued with, still takes its files.
  /// The first file sent to the Instance's default Library in its place
  /// ([sentToDefault]) is told through [onUnavailable], once; a file that
  /// reached the Library again lets a later loss be told again. Nothing
  /// for a file that follows the Account's upload Library.
  Future<void> _noteFolderLibrary(
    UploadItem item, {
    required bool sentToDefault,
    required void Function(UnavailableFolderLibrary folder) onUnavailable,
  }) async {
    final origin = item.origin;
    final library = item.library;
    if (origin == null || library == null) return;
    if (!sentToDefault && !item.reachedInstance) return;
    bool changes(WatchedFolder? f) =>
        f != null &&
        f.library?.id == library.id &&
        f.libraryAlerted != sentToDefault;
    if (!changes((await _watchedFolders.read()).byId(origin.folderId))) {
      return;
    }
    String? toldFor;
    await _watchedFolders.update(
      (state) => state.updateFolder(origin.folderId, (f) {
        if (!changes(f)) return f;
        if (sentToDefault) toldFor = f.name;
        return f.copyWith(libraryAlerted: sentToDefault);
      }),
    );
    if (toldFor case final folderName?) {
      onUnavailable((
        folderId: origin.folderId,
        folderName: folderName,
        libraryName: library.name,
      ));
    }
  }

  static void _countFailing(
    UploadItem item,
    void Function(FailingUpload upload) onFailing,
  ) {
    if (item.origin case final origin?
        when item.failedRuns == UploadItem.failedRunsToNotify) {
      onFailing((fileName: item.fileName, folderName: origin.folderName));
    }
  }

  /// Writes [item] to the queue and tells the app; false when the user
  /// removed it meanwhile and [onlyStored] kept it out.
  Future<bool> _write(UploadItem item, {bool onlyStored = false}) async {
    final persisted = persistUploadItem(item);
    final queue = await guardedMerge(
      _queue,
      _guard,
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
