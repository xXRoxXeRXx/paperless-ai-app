import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/background/app_locks.dart';
import '../../../core/background/device_state.dart';
import '../../../core/background/watched_folder_schedule.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credential_store.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/data/upload_ids.dart';
import '../../upload/data/upload_queue_sender.dart';
import '../../upload/data/upload_repository.dart';
import '../../../core/instance/instance_error.dart';
import '../data/instance_file_lookup.dart';
import '../data/watched_folder_alerts.dart';
import '../data/store_upload_queue.dart';
import '../data/watched_folder_sync.dart';

/// What one [WatchedFolderRun] did.
class WatchedFolderRunResult {
  const WatchedFolderRunResult({
    this.queued = 0,
    this.sent = 0,
    this.failed = 0,
    this.complete = true,
  });

  /// Files the syncs queued.
  final int queued;

  /// Files the Instances took.
  final int sent;

  /// Files that failed or were refused: each has its row in the app.
  final int failed;

  /// False when the time ran out: the next run goes on from there.
  final bool complete;
}

/// One background run of Watched Folders: for every Account with Watched
/// Folders, it syncs them and sends the Account's saved upload queue,
/// showing the upload progress as a notification.
///
/// On a metered network it leaves out the folders, and their files, that
/// wait for an unmetered one; it checks the network again for each Account
/// and before each file. It stops starting work at [budget]: the path
/// cache and the saved queue keep what is done, so the next run goes on
/// from there.
///
/// Reads every device seam from [container], so the background isolate
/// runs it with the device's and tests with fakes.
class WatchedFolderRun {
  WatchedFolderRun(this._container, {required this._l10n});

  /// WorkManager stops a run after 10 minutes; this leaves time to finish
  /// the file being sent.
  static const budget = Duration(minutes: 7);

  /// The least time between two updates of the progress notification:
  /// Android drops updates that come faster.
  static const progressEvery = Duration(milliseconds: 750);

  final ProviderContainer _container;
  final AppLocalizations _l10n;

  T _read<T>(ProviderListenable<T> provider) => _container.read(provider);

  Future<WatchedFolderRunResult> run() async {
    final now = _read(nowProvider);
    final deadline = now().add(budget);
    final folders = await _read(readAllWatchedFoldersProvider)();
    final accounts = (await _read(credentialStoreProvider).read()).accounts;
    final notifications = _read(localNotificationsProvider);
    final progress = _ProgressNotification(notifications, _l10n, now);

    var queued = 0;
    var sent = 0;
    var failed = 0;
    var complete = true;
    final failing = <FailingUpload>[];
    try {
      for (final account in accounts) {
        final watched = [
          for (final f in folders[account.id] ?? const <WatchedFolder>[])
            if (f.active) f,
        ];
        if (watched.isEmpty) continue;
        final metered = await _read(deviceStateProvider).isMeteredNetwork();
        if (metered && !watched.any((f) => f.allowMetered)) continue;
        if (!now().isBefore(deadline)) {
          complete = false;
          break;
        }
        final WatchedFolderRunResult result;
        try {
          result = await _runAccount(
            account,
            metered: metered,
            deadline: deadline,
            progress: progress,
            failing: failing,
          );
        } on AccountSignedOut {
          // The user signed out of it meanwhile: nothing left to do.
          continue;
        } on Object catch (error) {
          // One Account's trouble, such as a store that cannot be written,
          // keeps none of the others from syncing.
          _log('Background run failed for an Account', error);
          complete = false;
          continue;
        }
        queued += result.queued;
        sent += result.sent;
        failed += result.failed;
        if (!result.complete) complete = false;
      }
    } finally {
      await progress.hide();
      if (failing.isNotEmpty) await _alert((a) => a.failing(failing));
    }
    await _stopWhenNoneSyncs();
    return WatchedFolderRunResult(
      queued: queued,
      sent: sent,
      failed: failed,
      complete: complete,
    );
  }

  Future<WatchedFolderRunResult> _runAccount(
    Account account, {
    required bool metered,
    required DateTime deadline,
    required _ProgressNotification progress,
    required List<FailingUpload> failing,
  }) async {
    final id = account.id;
    final now = _read(nowProvider);
    final locks = _read(appLocksProvider);
    final signal = _read(queueChangeSignalProvider);
    final queue = _read(uploadQueueStoreForAccountProvider(id));
    final staging = _read(uploadStagingStoreForAccountProvider(id));
    final credentials = _read(credentialStoreProvider);
    // The user may sign out of the Account while this run works on it:
    // nothing is written back then.
    final guard = AccountDataGuard(
      accountId: id,
      locks: locks,
      signedIn: () async =>
          (await credentials.read()).accounts.any((a) => a.id == id),
    );
    final store = GuardedWatchedFolderStore(
      _read(watchedFolderStoreForAccountProvider(id)),
      guard,
    );

    final repository = AccountUploadRepository(
      account.credentials,
      _read(instanceClientFactoryProvider),
    );
    // Detected once, and only when a lookup or a send needs them. Null
    // when the Instance is out of reach; throws when it rejected the
    // credential, so the lookup queues nothing.
    Future<Capabilities?>? detected;
    Future<Capabilities?> capabilities() => detected ??= () async {
      try {
        return await repository.capabilities();
      } on Object catch (error) {
        if (_isRejection(error)) rethrow;
        _log('Background run could not reach the Instance', error);
        return null;
      }
    }();

    try {
      final sync = WatchedFolderSync(
        folders: _read(folderAccessProvider),
        store: store,
        queue: StoreUploadQueue(
          accountId: id,
          queue: queue,
          staging: staging,
          library: _read(uploadLibraryStoreForAccountProvider(id)),
          ids: _read(uploadIdsProvider),
          signal: signal,
          now: now,
          guard: guard,
        ),
        now: now,
        releaseFolder: _read(releaseUnwatchedFolderProvider),
        lockName: watchedFolderSyncLock(id),
        lookup: RepositoryFileLookup(repository, capabilities: capabilities),
        alerts: _read(watchedFolderAlertsProvider),
        locks: locks,
      );
      final synced = await sync.sync(metered: metered, deadline: deadline);

      final sender = UploadQueueSender(
        accountId: id,
        queue: queue,
        staging: staging,
        watchedFolders: store,
        repository: repository,
        locks: locks,
        signal: signal,
        now: now,
        isMetered: _read(deviceStateProvider).isMeteredNetwork,
        wait: _read(waitProvider),
        guard: guard,
      );
      // Out of time: no further request to the Instance.
      if (!now().isBefore(deadline)) {
        return WatchedFolderRunResult(queued: synced.queued, complete: false);
      }
      final waiting = await sender.waiting();
      // Nothing to send, and the Instance was not asked: no request.
      if (waiting.isEmpty && detected == null) {
        return WatchedFolderRunResult(
          queued: synced.queued,
          complete: synced.complete,
        );
      }
      Capabilities? accountCapabilities;
      var rejected = false;
      try {
        accountCapabilities = await capabilities();
      } on Object catch (error) {
        if (!_isRejection(error)) rethrow;
        rejected = true;
      }
      // The Instance rejected the credential, or the key may no longer
      // upload: the folders pause until the user resumes them, new files
      // stay unqueued, and files queued before wait for the app, which
      // says why.
      final problem = rejected
          ? WatchedFolderProblem.credentialRejected
          : accountCapabilities?.upload.isAvailable == false
          ? WatchedFolderProblem.uploadNotAllowed
          : null;
      if (problem != null) {
        if (await sync.pauseFor(problem)) {
          await _alert((a) => a.paused(id, problem));
        }
        return WatchedFolderRunResult(
          queued: synced.queued,
          complete: synced.complete,
        );
      }
      // The Instance is out of reach: the files wait for the next run,
      // and the run counts as failed for each of them.
      if (accountCapabilities == null) {
        failing.addAll(await sender.countUnreachable());
        return WatchedFolderRunResult(queued: synced.queued, complete: false);
      }
      if (waiting.isEmpty) {
        return WatchedFolderRunResult(
          queued: synced.queued,
          complete: synced.complete,
        );
      }
      final canTrack = accountCapabilities.canTrackProcessing;
      final result = await sender.send(
        canTrack: canTrack,
        capabilities: accountCapabilities,
        deadline: deadline,
        onProgress: progress.show,
      );
      failing.addAll(result.failing);
      for (final folder in result.unavailableLibraries) {
        await _alert((a) => a.libraryUnavailable(folder));
      }
      return WatchedFolderRunResult(
        queued: synced.queued,
        sent: result.sent,
        failed: result.failed,
        complete: synced.complete && result.left == 0,
      );
    } finally {
      repository.close();
    }
  }

  /// Stops the periodic run once no Watched Folder on the device syncs:
  /// this run may have paused them all (a rejected credential, no upload
  /// allowed) or found them not reachable, and the app, which would
  /// otherwise stop it, may not be opened for a long time.
  Future<void> _stopWhenNoneSyncs() async {
    try {
      final folders = await _read(readAllWatchedFoldersProvider)();
      if (folders.values.expand((f) => f).any((f) => f.active)) return;
      await _read(updateWatchedFolderScheduleProvider)();
    } on Object catch (error) {
      _log('Could not update the Watched Folder schedule', error);
    }
  }

  static bool _isRejection(Object error) =>
      error is UnauthorizedError ||
      error is InvalidApiKeyError ||
      error is InvalidApiTokenError;

  Future<void> _alert(
    Future<void> Function(WatchedFolderAlerts alerts) tell,
  ) async {
    try {
      await tell(_read(watchedFolderAlertsProvider));
    } on Object catch (error) {
      _log('Could not show a Watched Folder notification', error);
    }
  }

  void _log(String message, Object error) => unawaited(
    _read(
      appLoggerProvider,
    ).warning('watched-folders', message, detail: describeErrorForLog(error)),
  );
}

/// The progress notification of one run, updated no faster than Android
/// shows.
class _ProgressNotification {
  _ProgressNotification(this._notifications, this._l10n, this._now);

  final LocalNotifications _notifications;
  final AppLocalizations _l10n;
  final DateTime Function() _now;

  DateTime? _shownAt;
  var _shown = false;

  /// Updates go out one after another, so none lands after [hide].
  Future<void> _last = Future.value();

  void show(UploadSendProgress progress) {
    final at = _now();
    final done = progress.sent == progress.total;
    if (!done &&
        _shownAt != null &&
        at.difference(_shownAt!) < WatchedFolderRun.progressEvery) {
      return;
    }
    _shownAt = at;
    _shown = true;
    _last = _last.then(
      (_) => _notifications
          .showUploadProgress(
            channelName: _l10n.watchedFolderUploadChannel,
            title: _l10n.watchedFolderUploadProgressTitle,
            body: _l10n.watchedFolderUploadProgressBody(
              progress.sent,
              progress.total,
            ),
            fraction: progress.fraction,
          )
          .catchError((Object _) {}),
    );
  }

  Future<void> hide() async {
    await _last;
    if (_shown) await _notifications.hideUploadProgress();
  }
}
