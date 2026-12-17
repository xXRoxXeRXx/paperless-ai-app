import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../../core/storage/serial_queue.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';

export '../../../core/upload/folder_access.dart' show PickedFolder;
export '../../../core/upload/watched_folder_store.dart' show WatchedFolder;

/// Where the files a sync finds go: the Account's upload queue.
abstract interface class WatchedUploadQueue {
  /// The SHA-256 of every file from a Watched Folder that is queued but
  /// not on the Instance yet.
  Future<Set<String>> queuedHashes();

  /// Queues [files] for upload, each with its origin in [origins].
  Future<void> enqueue(List<UploadFile> files, List<UploadOrigin> origins);
}

/// What one sync did.
class WatchedFolderSyncResult {
  const WatchedFolderSyncResult({this.queued = 0, this.unreachable = const {}});

  /// Files queued for upload.
  final int queued;

  /// The ids of Watched Folders that could not be read.
  final Set<String> unreachable;
}

/// The Watched Folders of one Account: adds and removes them, and uploads
/// the files in them the Account has not uploaded yet.
///
/// A file is known by its SHA-256: once in the Account's upload record (see
/// [WatchedFolderState.uploaded]) it is never queued again, wherever it
/// lies, so moving or renaming it uploads nothing, while changing its
/// content uploads it as a new Document. The path cache keeps a file that
/// did not change (same size and last modified time) from being read
/// again. Files in the folders are only read, never changed.
///
/// Plain Dart: the app runs it from Settings; it needs no UI.
class WatchedFolderSync {
  WatchedFolderSync({
    required this._folders,
    required this._store,
    required this._queue,
    required this._now,
    Random? random,
  }) : _random = random ?? Random.secure();

  final FolderAccess _folders;
  final WatchedFolderStore _store;
  final WatchedUploadQueue _queue;
  final DateTime Function() _now;
  final Random _random;

  /// Runs adding, removing and syncing one after another, so two syncs
  /// never queue the same file.
  final _serial = SerialQueue();

  /// The Account's Watched Folders, in the order they were added.
  Future<List<WatchedFolder>> folders() async => (await _store.read()).folders;

  /// How many files in [folder] and its subfolders a sync would look at:
  /// those of types the app uploads, hidden ones left out. Throws
  /// [FolderNotReachable] when the folder cannot be read.
  Future<int> countFiles(PickedFolder folder) async =>
      _uploadable(await _folders.list(folder.uri)).length;

  /// Watches [folder] for the Account. With [uploadExisting], the files
  /// already in it are queued at once; without, they are set aside for good
  /// (their hashes enter the upload record). A folder already watched is
  /// returned as it is.
  Future<WatchedFolder> add(
    PickedFolder folder, {
    required bool uploadExisting,
  }) => _serial.run(() async {
    final state = await _store.read();
    final existing = state.folders.where((f) => f.uri == folder.uri);
    if (existing.isNotEmpty) return existing.first;

    final added = WatchedFolder(
      id: _newId(state),
      uri: folder.uri,
      name: folder.name,
    );
    await _store.update(
      (state) => state.copyWith(folders: [...state.folders, added]),
    );
    if (uploadExisting) {
      await _sync(added.id);
    } else {
      await _setAside(added);
    }
    return (await _store.read()).byId(added.id) ?? added;
  });

  /// Stops watching the folder [folderId] and forgets its path cache. The
  /// upload record stays: adding the folder again uploads nothing the
  /// Account already uploaded. The access to the folder is given up unless
  /// another Watched Folder of the Account uses it.
  Future<void> remove(String folderId) => _serial.run(() async {
    final removed = (await _store.read()).byId(folderId);
    if (removed == null) return;
    final state = await _store.update(
      (state) => state.copyWith(
        folders: [
          for (final f in state.folders)
            if (f.id != folderId) f,
        ],
        pathCache: {...state.pathCache}..remove(folderId),
      ),
    );
    if (!state.folders.any((f) => f.uri == removed.uri)) {
      await _folders.release(removed.uri);
    }
  });

  /// Looks through every Watched Folder of the Account once, or only
  /// [folderId], and queues each file the Account has not uploaded yet.
  Future<WatchedFolderSyncResult> sync({String? folderId}) =>
      _serial.run(() => _sync(folderId));

  Future<WatchedFolderSyncResult> _sync(String? only) async {
    final state = await _store.read();
    final known = {...state.uploaded, ...await _queue.queuedHashes()};
    final files = <UploadFile>[];
    final origins = <UploadOrigin>[];
    final unreachable = <String>{};

    for (final folder in state.folders) {
      if (only != null && folder.id != only) continue;
      final hashed = await _hashFolder(folder, state);
      if (hashed == null) {
        unreachable.add(folder.id);
        continue;
      }
      for (final (entry, sha256) in hashed) {
        if (!known.add(sha256)) continue;
        files.add(_uploadFile(entry));
        origins.add(
          UploadOrigin(
            folderId: folder.id,
            folderName: folder.name,
            sha256: sha256,
          ),
        );
      }
    }

    if (files.isNotEmpty) await _queue.enqueue(files, origins);
    return WatchedFolderSyncResult(
      queued: files.length,
      unreachable: unreachable,
    );
  }

  /// Records every file now in [folder] as uploaded, without uploading it.
  Future<void> _setAside(WatchedFolder folder) async {
    final hashed = await _hashFolder(folder, await _store.read());
    if (hashed == null) return;
    await _store.update(
      (state) => state.copyWith(
        uploaded: {...state.uploaded, for (final (_, h) in hashed) h},
      ),
    );
  }

  /// The hash of each uploadable file in [folder], read only where the
  /// path cache has no hash for its size and time; null when the folder
  /// cannot be read. Keeps the path cache of the files seen and the time.
  Future<List<(FolderEntry, String)>?> _hashFolder(
    WatchedFolder folder,
    WatchedFolderState state,
  ) async {
    final List<FolderEntry> entries;
    try {
      entries = _uploadable(await _folders.list(folder.uri));
    } on FolderNotReachable {
      return null;
    }
    final cached = state.pathCache[folder.id] ?? const {};
    final cache = <String, CachedHash>{};
    final hashed = <(FolderEntry, String)>[];
    for (final entry in entries) {
      final known = cached[entry.path];
      String hash;
      if (known != null && known.matches(entry.size, entry.lastModified)) {
        hash = known.sha256;
      } else {
        try {
          hash = (await sha256.bind(_folders.openRead(entry)).first).toString();
        } on FolderNotReachable {
          // Gone or unreadable since it was listed: tried again next time.
          continue;
        }
      }
      cache[entry.path] = CachedHash(
        size: entry.size,
        lastModified: entry.lastModified,
        sha256: hash,
      );
      hashed.add((entry, hash));
    }
    final at = _now();
    await _store.update((state) {
      if (state.byId(folder.id) == null) return state;
      return state.copyWith(
        folders: [
          for (final f in state.folders) f.id == folder.id ? f.synced(at) : f,
        ],
        pathCache: {...state.pathCache, folder.id: cache},
      );
    });
    return hashed;
  }

  UploadFile _uploadFile(FolderEntry entry) => UploadFile(
    name: entry.name,
    mimeType: UploadFile.typeOf(entry.name),
    length: entry.size,
    openRead: () => _folders.openRead(entry),
  );

  /// The files a sync looks at: of a type the app uploads, not hidden.
  static List<FolderEntry> _uploadable(List<FolderEntry> entries) => [
    for (final entry in entries)
      if (!entry.isHidden && UploadFile.mimeTypeFor(entry.name) != null) entry,
  ];

  String _newId(WatchedFolderState state) {
    while (true) {
      final id = [
        for (var i = 0; i < 12; i++) _random.nextInt(16).toRadixString(16),
      ].join();
      if (state.byId(id) == null) return id;
    }
  }
}
