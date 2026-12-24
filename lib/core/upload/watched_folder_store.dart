import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../background/app_locks.dart';
import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../credentials/credential_store.dart';
import '../storage/private_file_directory.dart';
import 'folder_access.dart';
import 'upload_library_store.dart';

/// Why the app stopped syncing a Watched Folder by itself.
enum WatchedFolderProblem {
  /// The folder's permission was revoked, or it or its storage is gone.
  /// The user grants the access again.
  notReachable,

  /// The Account's Capabilities no longer allow uploads. The user resumes
  /// the folder once that is fixed.
  uploadNotAllowed,

  /// The Instance rejected the Account's API Key or API Token. The user
  /// resumes the folder after signing in again.
  credentialRejected;

  static WatchedFolderProblem? tryParse(Object? raw) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// The tag every upload from a Watched Folder carries when the user
/// switched it on: the device's name, as the user may have edited it.
class DeviceTag {
  const DeviceTag({required this.name, this.id, this.missing = false});

  /// The tag's name. Paperless-AI is sent the name and creates the tag
  /// when it is missing.
  final String name;

  /// The tag's id on a Paperless-ngx Instance, which is sent the id;
  /// null on Paperless-AI.
  final int? id;

  /// The Paperless-ngx Instance no longer has the tag [id]: uploads go on
  /// without it, and the folder says so until the user sets the tag up
  /// again. The app never creates it again by itself.
  final bool missing;

  DeviceTag asMissing() => DeviceTag(name: name, id: id, missing: true);

  Map<String, Object?> toJson() => {
    'name': name,
    'id': ?id,
    if (missing) 'missing': true,
  };

  static DeviceTag? tryParse(Object? json) => switch (json) {
    {'name': final String name} when name.trim().isNotEmpty => DeviceTag(
      name: name,
      id: switch (json['id']) {
        final int id => id,
        _ => null,
      },
      missing: json['missing'] == true,
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is DeviceTag &&
      other.name == name &&
      other.id == id &&
      other.missing == missing;

  @override
  int get hashCode => Object.hash(name, id, missing);
}

/// A Watched Folder: a folder on this device, with its subfolders, bound to
/// one Account, whose new files the app uploads to that Account's Instance.
class WatchedFolder {
  const WatchedFolder({
    required this.id,
    required this.uri,
    required this.name,
    this.lastSyncedAt,
    this.allowMetered = false,
    this.paused = false,
    this.problem,
    this.deviceTag,
    this.library,
    this.libraryAlerted = false,
  });

  /// Stable local id; names the folder in the path cache and the upload
  /// queue.
  final String id;

  /// The tree URI the app holds the read permission for.
  final String uri;

  /// The folder's name, for display.
  final String name;

  /// When its files were last looked through; null before the first time.
  final DateTime? lastSyncedAt;

  /// Whether its files are uploaded on a metered network (mobile data) as
  /// well; by default only on Wi-Fi or another unmetered network.
  final bool allowMetered;

  /// Paused by the user: not synced, its setup kept.
  final bool paused;

  /// Why the app stopped syncing it; null while nothing is wrong.
  final WatchedFolderProblem? problem;

  /// The tag its uploads carry; null while the option is off (the
  /// default).
  final DeviceTag? deviceTag;

  /// The folder's own upload Library, which its files go to; null while
  /// it follows the Account's upload Library (the default).
  final UploadLibrary? library;

  /// The background run told the user that [library] is no longer
  /// available, so its files went to the Instance's default Library: told
  /// once, until the user chooses the folder's Library again or a file
  /// reaches [library] again.
  final bool libraryAlerted;

  /// Whether syncs look through it: neither paused nor stopped by a
  /// problem.
  bool get active => !paused && problem == null;

  WatchedFolder copyWith({
    DateTime? lastSyncedAt,
    bool? allowMetered,
    bool? paused,
    WatchedFolderProblem? problem,
    bool clearProblem = false,
    DeviceTag? deviceTag,
    bool clearDeviceTag = false,
    UploadLibrary? library,
    bool clearLibrary = false,
    bool? libraryAlerted,
  }) => WatchedFolder(
    id: id,
    uri: uri,
    name: name,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    allowMetered: allowMetered ?? this.allowMetered,
    paused: paused ?? this.paused,
    problem: clearProblem ? null : problem ?? this.problem,
    deviceTag: clearDeviceTag ? null : deviceTag ?? this.deviceTag,
    library: clearLibrary ? null : library ?? this.library,
    libraryAlerted: libraryAlerted ?? this.libraryAlerted,
  );

  WatchedFolder synced(DateTime at) => copyWith(lastSyncedAt: at);

  Map<String, Object?> toJson() => {
    'id': id,
    'uri': uri,
    'name': name,
    if (lastSyncedAt case final at?) 'lastSyncedAt': at.millisecondsSinceEpoch,
    if (allowMetered) 'allowMetered': true,
    if (paused) 'paused': true,
    if (problem case final problem?) 'problem': problem.name,
    if (deviceTag case final tag?) 'deviceTag': tag.toJson(),
    if (library case final library?) 'library': library.toJson(),
    if (libraryAlerted) 'libraryAlerted': true,
  };

  static WatchedFolder? tryParse(Object? json) => switch (json) {
    {'id': final String id, 'uri': final String uri, 'name': final String name}
        when id.isNotEmpty =>
      WatchedFolder(
        id: id,
        uri: uri,
        name: name,
        lastSyncedAt: switch (json['lastSyncedAt']) {
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
          _ => null,
        },
        allowMetered: json['allowMetered'] == true,
        paused: json['paused'] == true,
        problem: WatchedFolderProblem.tryParse(json['problem']),
        deviceTag: DeviceTag.tryParse(json['deviceTag']),
        library: UploadLibrary.tryParse(json['library']),
        libraryAlerted: json['libraryAlerted'] == true,
      ),
    _ => null,
  };
}

/// The hash of a file as it was when last hashed: unchanged while its
/// size and last modified time are the same.
class CachedHash {
  const CachedHash({
    required this.size,
    required this.lastModified,
    required this.sha256,
  });

  final int size;
  final int lastModified;
  final String sha256;

  /// Whether a file of [size], last modified at [lastModified], is the
  /// one hashed. An unknown time (0) never matches: a file rewritten with
  /// the same size could not be told apart.
  bool matches(int size, int lastModified) =>
      lastModified != 0 &&
      this.size == size &&
      this.lastModified == lastModified;

  List<Object> toJson() => [size, lastModified, sha256];

  static CachedHash? tryParse(Object? json) => switch (json) {
    [final int size, final int lastModified, final String sha256] => CachedHash(
      size: size,
      lastModified: lastModified,
      sha256: sha256,
    ),
    _ => null,
  };
}

/// The size and last modified time a file had when its folder was added:
/// they tell a file the user declined from one that came later.
class FileStamp {
  const FileStamp({required this.size, required this.lastModified});

  final int size;

  /// In milliseconds since the epoch; 0 when unknown.
  final int lastModified;

  List<Object> toJson() => [size, lastModified];

  static FileStamp? tryParse(Object? json) => switch (json) {
    [final int size, final int lastModified] => FileStamp(
      size: size,
      lastModified: lastModified,
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is FileStamp &&
      other.size == size &&
      other.lastModified == lastModified;

  @override
  int get hashCode => Object.hash(size, lastModified);
}

/// What is kept of a Watched Folder the user removed, for its files still
/// in the upload queue.
class RemovedWatchedFolder {
  const RemovedWatchedFolder({
    required this.id,
    required this.uri,
    required this.allowMetered,
  });

  final String id;
  final String uri;

  /// [WatchedFolder.allowMetered] as it was when the folder was removed.
  final bool allowMetered;

  Map<String, Object?> toJson() => {
    'id': id,
    'uri': uri,
    if (allowMetered) 'allowMetered': true,
  };

  static RemovedWatchedFolder? tryParse(Object? json) => switch (json) {
    {'id': final String id, 'uri': final String uri} => RemovedWatchedFolder(
      id: id,
      uri: uri,
      allowMetered: json['allowMetered'] == true,
    ),
    _ => null,
  };
}

/// What the device keeps for one Account's Watched Folders.
class WatchedFolderState {
  const WatchedFolderState({
    this.folders = const [],
    this.uploaded = const {},
    this.pathCache = const {},
    this.declined = const {},
    this.removed = const [],
  });

  static const empty = WatchedFolderState();

  /// The Account's Watched Folders, in the order they were added.
  final List<WatchedFolder> folders;

  /// The upload record: the SHA-256 of every file the app uploaded from a
  /// Watched Folder of this Account, that the Instance rejected, or that
  /// the user declined when the folder was added. A file with one of these
  /// hashes is never uploaded again, even when its Document was deleted on
  /// the Instance.
  final Set<String> uploaded;

  /// Per Watched Folder id, the hash of each file by its path below the
  /// folder, so that unchanged files are not read again.
  final Map<String, Map<String, CachedHash>> pathCache;

  /// Per Watched Folder id, the files the user declined to upload when
  /// adding the folder and whose hash is not in [uploaded] yet, by their
  /// path below the folder. Kept with the folder from the start, so that
  /// they are never taken for new ones, also when the app is killed before
  /// it read them or a file cannot be read.
  final Map<String, Map<String, FileStamp>> declined;

  /// The folders the user removed: their queued files still follow the
  /// network setting (see [idsAllowingMetered]).
  final List<RemovedWatchedFolder> removed;

  /// The ids of the folders whose files may be sent on a metered network.
  /// A removed folder keeps the setting it had, unless the same folder was
  /// added again: then the setting it has now counts.
  Set<String> get idsAllowingMetered => {
    for (final f in folders)
      if (f.allowMetered) f.id,
    for (final r in removed)
      if (folders.where((f) => f.uri == r.uri).firstOrNull?.allowMetered ??
          r.allowMetered)
        r.id,
  };

  /// This state without the folder [id], of which only what its queued
  /// files need is kept in [removed].
  WatchedFolderState withoutFolder(String id) => copyWith(
    folders: [
      for (final f in folders)
        if (f.id != id) f,
    ],
    pathCache: {...pathCache}..remove(id),
    declined: {...declined}..remove(id),
    removed: [
      ...removed,
      for (final f in folders)
        if (f.id == id)
          RemovedWatchedFolder(
            id: f.id,
            uri: f.uri,
            allowMetered: f.allowMetered,
          ),
    ],
  );

  WatchedFolder? byId(String id) =>
      folders.where((f) => f.id == id).firstOrNull;

  /// This state with the folder [id] replaced by [change] of it.
  WatchedFolderState updateFolder(
    String id,
    WatchedFolder Function(WatchedFolder folder) change,
  ) => copyWith(folders: [for (final f in folders) f.id == id ? change(f) : f]);

  WatchedFolderState copyWith({
    List<WatchedFolder>? folders,
    Set<String>? uploaded,
    Map<String, Map<String, CachedHash>>? pathCache,
    Map<String, Map<String, FileStamp>>? declined,
    List<RemovedWatchedFolder>? removed,
  }) => WatchedFolderState(
    folders: folders ?? this.folders,
    uploaded: uploaded ?? this.uploaded,
    pathCache: pathCache ?? this.pathCache,
    declined: declined ?? this.declined,
    removed: removed ?? this.removed,
  );

  Map<String, Object?> toJson() => {
    'folders': [for (final f in folders) f.toJson()],
    'uploaded': uploaded.toList(),
    'pathCache': {
      for (final MapEntry(key: folderId, value: paths) in pathCache.entries)
        folderId: {
          for (final MapEntry(key: path, value: hash) in paths.entries)
            path: hash.toJson(),
        },
    },
    if (declined.isNotEmpty)
      'declined': {
        for (final MapEntry(key: folderId, value: paths) in declined.entries)
          folderId: {
            for (final MapEntry(key: path, value: stamp) in paths.entries)
              path: stamp.toJson(),
          },
      },
    if (removed.isNotEmpty) 'removed': [for (final r in removed) r.toJson()],
  };

  /// [empty] for anything unreadable, so a damaged file never stops the
  /// app; the upload record is then rebuilt from the Instance's answers.
  static WatchedFolderState parse(String? raw) {
    if (raw == null) return empty;
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return empty;
    }
    if (json is! Map) return empty;
    return WatchedFolderState(
      folders: [
        if (json['folders'] case final List folders)
          for (final f in folders) ?WatchedFolder.tryParse(f),
      ],
      uploaded: {
        if (json['uploaded'] case final List hashes)
          for (final h in hashes)
            if (h is String) h,
      },
      pathCache: {
        if (json['pathCache'] case final Map cache)
          for (final MapEntry(:key, :value) in cache.entries)
            if (key is String && value is Map)
              key: {
                for (final MapEntry(key: path, value: hash) in value.entries)
                  if (path is String) path: ?CachedHash.tryParse(hash),
              },
      },
      declined: {
        if (json['declined'] case final Map declined)
          for (final MapEntry(:key, :value) in declined.entries)
            if (key is String && value is Map)
              key: {
                for (final MapEntry(key: path, value: stamp) in value.entries)
                  if (path is String) path: ?FileStamp.tryParse(stamp),
              },
      },
      removed: [
        if (json['removed'] case final List removed)
          for (final r in removed) ?RemovedWatchedFolder.tryParse(r),
      ],
    );
  }
}

/// Keeps one Account's Watched Folders, upload record and path cache on
/// the device (device seam). Deleted on sign-out.
abstract interface class WatchedFolderStore {
  Future<WatchedFolderState> read();

  /// Replaces the state with what [change] makes of it, after every update
  /// asked for before, and returns the new state.
  Future<WatchedFolderState> update(
    WatchedFolderState Function(WatchedFolderState state) change,
  );

  /// Deletes everything this store holds.
  Future<void> clear();
}

/// Keeps the state as one JSON file in the app's support directory, out of
/// device backups. Updates hold [lockName] in [locks], so the app and the
/// background run never overwrite each other's.
class FileWatchedFolderStore implements WatchedFolderStore {
  FileWatchedFolderStore({
    required Future<Directory> Function() directory,
    required this.lockName,
    AppLocks? locks,
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _locks = locks ?? InProcessAppLocks(),
       _files = PrivateFileDirectory(
         directory,
         excludeFromBackup: excludeFromBackup,
       );

  static const _name = 'watched_folders.json';

  final String lockName;
  final AppLocks _locks;
  final PrivateFileDirectory _files;

  @override
  Future<WatchedFolderState> read() => _files.run(
    (files) async => WatchedFolderState.parse(await files.readString(_name)),
  );

  @override
  Future<WatchedFolderState> update(
    WatchedFolderState Function(WatchedFolderState state) change,
  ) => _locks.hold(
    lockName,
    () => _files.run((files) async {
      final next = change(
        WatchedFolderState.parse(await files.readString(_name)),
      );
      await files.writeString(_name, jsonEncode(next.toJson()));
      return next;
    }),
  );

  @override
  Future<void> clear() => _files.run((files) => files.clear());
}

/// Keeps on the Watched Folder [folderId] whether its own upload Library
/// [library], which one of its files was queued with, is [available]:
/// a file reached it, or went to the Instance's default Library in its
/// place. Nothing for a folder whose own Library is another one now, or
/// that follows the Account's.
///
/// Returns the folder's name when the Library has just been found no
/// longer available: the user is told once, until it is chosen again
/// ([WatchedFolder.libraryAlerted]) or a file reaches it again.
Future<String?> noteFolderLibrary(
  WatchedFolderStore store, {
  required String folderId,
  required UploadLibrary library,
  required bool available,
}) async {
  bool changes(WatchedFolder? f) =>
      f != null && f.library?.id == library.id && f.libraryAlerted == available;
  if (!changes((await store.read()).byId(folderId))) return null;
  String? told;
  await store.update(
    (state) => state.updateFolder(folderId, (f) {
      if (!changes(f)) return f;
      if (!available) told = f.name;
      return f.copyWith(libraryAlerted: !available);
    }),
  );
  return told;
}

/// The lock held while the Watched Folders of the Account [accountId] are
/// added, removed or synced: by the app or the background run.
String watchedFolderSyncLock(String accountId) =>
    accountScoped('watched-folder-sync', accountId);

/// The directory that holds the Account [accountId]'s Watched Folders.
Future<Directory> watchedFolderDirectory(String accountId) async {
  final base = await getApplicationSupportDirectory();
  final name = accountScoped('watched_folders', accountId);
  return Directory('${base.path}${Platform.pathSeparator}$name');
}

/// The Watched Folder store of the Account with the given id. Tests
/// override it with a fake.
final watchedFolderStoreForAccountProvider =
    Provider.family<WatchedFolderStore, String>(
      (ref, accountId) => FileWatchedFolderStore(
        directory: () => watchedFolderDirectory(accountId),
        lockName: accountScoped('watched-folder-store', accountId),
        locks: ref.watch(appLocksProvider),
      ),
    );

/// The Watched Folder store of the active Account.
final watchedFolderStoreProvider = Provider<WatchedFolderStore>(
  (ref) => ref.watch(
    watchedFolderStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);

/// The Watched Folders of every Account on the device, by Account id.
typedef ReadAllWatchedFolders =
    Future<Map<String, List<WatchedFolder>>> Function();

final readAllWatchedFoldersProvider = Provider<ReadAllWatchedFolders>(
  (ref) => () async {
    final accounts = await ref.read(credentialStoreProvider).read();
    return {
      for (final id in {
        Account.legacyId,
        for (final a in accounts.accounts) a.id,
      })
        id: (await ref.read(watchedFolderStoreForAccountProvider(id)).read())
            .folders,
    };
  },
);

/// Gives up the access to the folder [uri] unless a Watched Folder of any
/// Account on the device still uses it: the permission belongs to the app,
/// so every Account shares it. Call it after the folder left a store.
typedef ReleaseUnwatchedFolder = Future<void> Function(String uri);

final releaseUnwatchedFolderProvider = Provider<ReleaseUnwatchedFolder>(
  (ref) => (uri) async {
    final all = await ref.read(readAllWatchedFoldersProvider)();
    if (all.values.expand((f) => f).any((f) => f.uri == uri)) return;
    await ref.read(folderAccessProvider).release(uri);
  },
);
