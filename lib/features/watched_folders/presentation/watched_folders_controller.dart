import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../upload/presentation/upload_controller.dart';
import '../data/watched_folder_sync.dart';

export '../data/watched_folder_sync.dart';

/// The active Account's upload queue, as the place a sync queues files.
class _UploadControllerQueue implements WatchedUploadQueue {
  const _UploadControllerQueue(this._controller);

  final UploadController _controller;

  @override
  Future<Set<String>> queuedHashes() => _controller.queuedWatchedHashes();

  @override
  Future<void> enqueue(List<(UploadFile, UploadOrigin)> files) =>
      _controller.enqueueFromWatchedFolders(files);
}

/// The Watched Folder sync of the active Account, queueing into its upload
/// queue. One per Account, so its syncs never overlap.
final watchedFolderSyncProvider = Provider<WatchedFolderSync>(
  (ref) => WatchedFolderSync(
    folders: ref.watch(folderAccessProvider),
    store: ref.watch(watchedFolderStoreProvider),
    queue: _UploadControllerQueue(ref.watch(uploadControllerProvider.notifier)),
    now: ref.watch(nowProvider),
    releaseFolder: ref.watch(releaseUnwatchedFolderProvider),
  ),
);

/// The active Account's Watched Folders, and what the user does with them
/// in Settings.
class WatchedFoldersController extends AsyncNotifier<List<WatchedFolder>> {
  WatchedFolderSync get _sync => ref.read(watchedFolderSyncProvider);

  @override
  Future<List<WatchedFolder>> build() =>
      ref.watch(watchedFolderSyncProvider).folders();

  /// Opens the system folder picker; null when the user cancelled.
  Future<PickedFolder?> pick() => ref.read(folderAccessProvider).pick();

  /// Whether [folder] is a Watched Folder of the Account already.
  Future<bool> isWatched(PickedFolder folder) async =>
      (await _sync.folders()).any((f) => f.uri == folder.uri);

  /// See [WatchedFolderSync.countFiles].
  Future<int> countFiles(PickedFolder folder) => _sync.countFiles(folder);

  /// Watches [folder]; see [WatchedFolderSync.add].
  Future<WatchedFolder> add(
    PickedFolder folder, {
    required bool uploadExisting,
  }) async {
    final added = await _sync.add(folder, uploadExisting: uploadExisting);
    await _reload();
    return added;
  }

  /// Gives up the access to [folder] when the user did not add it after
  /// all, unless a Watched Folder of any Account uses it.
  Future<void> discard(PickedFolder folder) =>
      ref.read(releaseUnwatchedFolderProvider)(folder.uri);

  /// See [WatchedFolderSync.remove].
  Future<void> remove(String folderId) async {
    await _sync.remove(folderId);
    await _reload();
  }

  /// Looks through the folder [folderId] now and queues its new files.
  Future<WatchedFolderSyncResult> syncNow(String folderId) async {
    final result = await _sync.sync(folderId: folderId);
    await _reload();
    return result;
  }

  Future<void> _reload() async {
    final folders = await _sync.folders();
    if (ref.mounted) state = AsyncData(folders);
  }
}

final watchedFoldersProvider =
    AsyncNotifierProvider<WatchedFoldersController, List<WatchedFolder>>(
      WatchedFoldersController.new,
    );
