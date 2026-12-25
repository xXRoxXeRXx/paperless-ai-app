import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/background/app_locks.dart';
import '../../../core/background/device_state.dart';
import '../../../core/background/watched_folder_schedule.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../upload/presentation/upload_controller.dart';
import '../data/device_tag_setup.dart';
import '../data/instance_file_lookup.dart';
import '../data/watched_folder_alerts.dart';
import '../data/watched_folder_sync.dart';

export '../data/device_tag_setup.dart'
    show DeviceTagNotAllowed, DeviceTagReady, DeviceTagSetupResult;
export '../data/watched_folder_sync.dart';

/// The active Account's upload queue, as the place a sync queues files.
/// It takes files only while the Account it was made for is active.
class _UploadControllerQueue implements WatchedUploadQueue {
  const _UploadControllerQueue(this._controller, this._accountId);

  /// Shared by every Account: it holds the queue of the active one.
  final UploadController _controller;

  /// The Account the sync started for.
  final String _accountId;

  @override
  Future<Set<String>> queuedHashes() => _controller.queuedWatchedHashes();

  @override
  Future<void> removeLost(Set<String> sha256s) =>
      _controller.removeLostWatched(sha256s, accountId: _accountId);

  @override
  Future<bool> enqueue(
    List<(UploadFile, UploadOrigin)> files, {
    Map<String, UploadLibrary> libraries = const {},
  }) => _controller.enqueueFromWatchedFolders(
    files,
    accountId: _accountId,
    libraries: libraries,
  );
}

/// The Watched Folder sync of the active Account, queueing into its upload
/// queue. Its syncs never overlap one of the background run.
final watchedFolderSyncProvider = Provider<WatchedFolderSync>(
  (ref) => WatchedFolderSync(
    folders: ref.watch(folderAccessProvider),
    store: ref.watch(watchedFolderStoreProvider),
    queue: _UploadControllerQueue(
      ref.watch(uploadControllerProvider.notifier),
      ref.watch(activeAccountIdProvider),
    ),
    now: ref.watch(nowProvider),
    releaseFolder: ref.watch(releaseUnwatchedFolderProvider),
    lockName: watchedFolderSyncLock(ref.watch(activeAccountIdProvider)),
    alerts: ref.watch(watchedFolderAlertsProvider),
    lookup: switch (ref.watch(uploadRepositoryProvider)) {
      final repository? => RepositoryFileLookup(
        repository,
        capabilities: () async => ref.read(capabilitiesProvider).current,
      ),
      null => null,
    },
    locks: ref.watch(appLocksProvider),
  ),
);

/// The active Account's Watched Folders, and what the user does with them
/// in Settings.
class WatchedFoldersController extends AsyncNotifier<List<WatchedFolder>> {
  WatchedFolderSync get _sync => ref.read(watchedFolderSyncProvider);

  @override
  Future<List<WatchedFolder>> build() {
    // Sending a file can change its folder (a lost device tag), and so can
    // a background run, which the upload queue learns of: read the folders
    // again whenever a file's stage changes.
    ref.listen(
      uploadControllerProvider.select(
        (s) => [for (final i in s.items) '${i.id}:${i.stage.name}'].join(','),
      ),
      (_, _) => _reload(),
    );
    return ref.watch(watchedFolderSyncProvider).folders();
  }

  /// Opens the system folder picker; null when the user cancelled.
  Future<PickedFolder?> pick() => ref.read(folderAccessProvider).pick();

  /// Whether [folder] is a Watched Folder of the Account already.
  Future<bool> isWatched(PickedFolder folder) async =>
      (await _sync.folders()).any((f) => f.uri == folder.uri);

  /// See [WatchedFolderSync.countFiles].
  Future<int> countFiles(PickedFolder folder) => _sync.countFiles(folder);

  /// The name suggested for a device tag: the device's name, else its
  /// model.
  Future<String> suggestedDeviceTagName() =>
      ref.read(suggestedDeviceTagNameProvider.future);

  /// Whether a device tag that does not exist yet can be made for the
  /// Account; see [DeviceTagSetup.canAddTags].
  bool get canAddDeviceTags =>
      ref.read(deviceTagSetupProvider)?.canAddTags ?? false;

  /// Makes the device tag named [name] ready on the Instance, adding it on
  /// Paperless-ngx when it is missing and the user may. Throws an
  /// [InstanceError] when a request fails.
  Future<DeviceTagSetupResult> setUpDeviceTag(String name) async {
    final setup = ref.read(deviceTagSetupProvider);
    if (setup == null) throw const UnreachableError();
    return setup.setUp(name);
  }

  /// Watches [folder]; see [WatchedFolderSync.add]. When only its first
  /// sync fails, the folder is watched all the same: the next sync goes on.
  Future<WatchedFolder> add(
    PickedFolder folder, {
    required bool uploadExisting,
    DeviceTag? deviceTag,
  }) async {
    final sync = _sync;
    final logger = ref.read(appLoggerProvider);
    WatchedFolder added;
    try {
      added = await sync.add(
        folder,
        uploadExisting: uploadExisting,
        deviceTag: deviceTag,
      );
    } on Object catch (error) {
      final stored = (await sync.folders())
          .where((f) => f.uri == folder.uri)
          .firstOrNull;
      if (stored == null) rethrow;
      unawaited(
        logger.warning(
          'watched_folders',
          'The first sync of a Watched Folder failed',
          detail: describeErrorForLog(error),
        ),
      );
      added = stored;
    }
    await _reload();
    await _reschedule();
    return added;
  }

  /// See [WatchedFolderSync.setPaused].
  Future<void> setPaused(String folderId, {required bool paused}) async {
    await _sync.setPaused(folderId, paused: paused);
    await _reload();
    await _reschedule();
  }

  /// Reopens the folder picker at [folder], which is not reachable. When
  /// the user picks that folder, it syncs again with its setup, upload
  /// record and path cache. False when they picked another folder, whose
  /// access is given up again; null when they cancelled.
  Future<bool?> grantAccessAgain(WatchedFolder folder) async {
    final folders = ref.read(folderAccessProvider);
    final picked = await folders.pick(initialUri: folder.uri);
    if (picked == null) return null;
    if (picked.uri != folder.uri) {
      await ref.read(releaseUnwatchedFolderProvider)(picked.uri);
      return false;
    }
    await _sync.restoreAccess(folder.id);
    await _reload();
    await _reschedule();
    return true;
  }

  /// See [WatchedFolderSync.setDeviceTag].
  Future<void> setDeviceTag(String folderId, DeviceTag? tag) async {
    await _sync.setDeviceTag(folderId, tag);
    await _reload();
  }

  /// See [WatchedFolderSync.setLibrary].
  Future<void> setLibrary(String folderId, UploadLibrary? library) async {
    await _sync.setLibrary(folderId, library);
    await _reload();
  }

  /// See [WatchedFolderSync.setAllowMetered].
  Future<void> setAllowMetered(String folderId, {required bool allow}) async {
    await _sync.setAllowMetered(folderId, allow: allow);
    await _reload();
    await _reschedule();
    // Files held for an unmetered network may go now.
    if (ref.mounted) {
      unawaited(ref.read(uploadControllerProvider.notifier).sendAllowed());
    }
  }

  /// Whether files of the folder [folderId] wait in the queue for now: it
  /// uploads on unmetered networks only, and this one is metered.
  Future<bool> waitsForUnmetered(String folderId) async {
    final device = ref.read(deviceStateProvider);
    final folders = await _sync.folders();
    return folders.any((f) => f.id == folderId && !f.allowMetered) &&
        await device.isMeteredNetwork();
  }

  /// Gives up the access to [folder] when the user did not add it after
  /// all, unless a Watched Folder of any Account uses it.
  Future<void> discard(PickedFolder folder) =>
      ref.read(releaseUnwatchedFolderProvider)(folder.uri);

  /// See [WatchedFolderSync.remove].
  Future<void> remove(String folderId) async {
    await _sync.remove(folderId);
    await _reload();
    await _reschedule();
  }

  /// Looks through the folder [folderId] now and queues its new files. On
  /// a metered network they stay in the queue unless the folder may use it
  /// (see [waitsForUnmetered]).
  /// A folder found not reachable may leave none to sync in the
  /// background.
  Future<WatchedFolderSyncResult> syncNow(String folderId) async {
    final result = await _sync.sync(folderId: folderId);
    await _reload();
    if (result.unreachable.isNotEmpty) await _reschedule();
    return result;
  }

  Future<void> _reschedule() => ref.read(updateWatchedFolderScheduleProvider)();

  Future<void> _reload() async {
    final folders = await _sync.folders();
    if (ref.mounted) state = AsyncData(folders);
  }
}

final watchedFoldersProvider =
    AsyncNotifierProvider<WatchedFoldersController, List<WatchedFolder>>(
      WatchedFoldersController.new,
    );
