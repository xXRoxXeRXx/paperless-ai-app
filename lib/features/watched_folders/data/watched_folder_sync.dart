import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../../core/background/app_locks.dart';
import '../../../core/upload/folder_access.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import 'instance_file_lookup.dart';
import 'watched_folder_alerts.dart';

export '../../../core/upload/folder_access.dart' show PickedFolder;
export '../../../core/upload/watched_folder_store.dart'
    show DeviceTag, WatchedFolder, WatchedFolderProblem;

/// Where the files a sync finds go: the Account's upload queue.
abstract interface class WatchedUploadQueue {
  /// The SHA-256 of every file from a Watched Folder that is in the
  /// queue, also one already on the Instance, but not one that has no staged
  /// copy to send (see `queuedWatchedItemsIn`).
  Future<Set<String>> queuedHashes();

  /// Takes the items without a staged copy that [queuedHashes] leaves out
  /// and whose file is one of [sha256s] out of the queue: these files are
  /// done with, so no sync stages them again.
  Future<void> removeLost(Set<String> sha256s);

  /// Queues [files] for upload, each with its origin. One the queue still
  /// has without a staged copy takes that item's place and keeps its upload
  /// Library. [libraries] holds the own upload Library of each Watched
  /// Folder that has one, by the folder's id: its files go there. The files
  /// of the other folders go to the Account's upload Library.
  ///
  /// False when the queue no longer takes files for the Account the sync
  /// started for, such as after an Account switch: none was queued, and
  /// that Account's next sync finds them again.
  Future<bool> enqueue(
    List<(UploadFile, UploadOrigin)> files, {
    Map<String, UploadLibrary> libraries = const {},
  });
}

/// What one sync did.
class WatchedFolderSyncResult {
  const WatchedFolderSyncResult({
    this.queued = 0,
    this.unreachable = const {},
    this.waitingForUnmetered = const {},
    this.complete = true,
    this.accountLeft = false,
  });

  /// Files queued for upload.
  final int queued;

  /// The ids of Watched Folders that could not be read: now not
  /// reachable.
  final Set<String> unreachable;

  /// The ids of Watched Folders left out on a metered network.
  final Set<String> waitingForUnmetered;

  /// False when the time ran out before every folder was looked through,
  /// or the Account was left before the files were queued: the next sync
  /// goes on where this one stopped.
  final bool complete;

  /// True when new files were found but not queued, as the Account was
  /// left meanwhile (a switch or sign-out): its next sync queues them.
  final bool accountLeft;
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
    required this._releaseFolder,
    required this._lockName,
    this._lookup,
    this._alerts,
    AppLocks? locks,
    Random? random,
  }) : _locks = locks ?? InProcessAppLocks(),
       _random = random ?? Random.secure();

  final FolderAccess _folders;
  final WatchedFolderStore _store;
  final WatchedUploadQueue _queue;
  final DateTime Function() _now;
  final ReleaseUnwatchedFolder _releaseFolder;
  final Random _random;

  /// Asks the Instance about files the upload record does not have; none
  /// is asked without it.
  final InstanceFileLookup? _lookup;

  /// Told once when a folder becomes not reachable.
  final WatchedFolderAlerts? _alerts;

  /// Adding, removing and syncing hold this lock, in the app and in the
  /// background run alike, so two syncs never queue the same file.
  final AppLocks _locks;
  final String _lockName;

  Future<T> _exclusive<T>(Future<T> Function() action) =>
      _locks.hold(_lockName, action);

  /// The Account's Watched Folders, in the order they were added.
  Future<List<WatchedFolder>> folders() async => (await _store.read()).folders;

  /// How many files in [folder] and its subfolders a sync would look at:
  /// those of types the app uploads, hidden ones left out. Throws
  /// [FolderNotReachable] when the folder cannot be read.
  Future<int> countFiles(PickedFolder folder) async =>
      (await _listPicked(folder)).length;

  /// The files of [folder] a sync would look at, while the user adds it.
  /// Any failure means that it cannot be added: it is thrown as a
  /// [FolderNotReachable] with its cause.
  Future<List<FolderEntry>> _listPicked(PickedFolder folder) async {
    try {
      return _uploadable(await _folders.list(folder.uri));
    } on FolderNotReachable {
      rethrow;
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(FolderNotReachable(error), stackTrace);
    }
  }

  /// Watches [folder] for the Account. With [uploadExisting], the files
  /// already in it are queued at once; without, they are set aside for good:
  /// they are kept as declined together with the folder, until their hashes
  /// are in the upload record. Its uploads carry [deviceTag] when given. A
  /// folder already watched is returned as it is.
  ///
  /// Throws [FolderNotReachable] when the folder cannot be read: it is not
  /// watched then, as the files already in it could not be told from new
  /// ones later. Whenever adding fails, the access to the folder is given up
  /// unless it was stored before the failure.
  Future<WatchedFolder> add(
    PickedFolder folder, {
    required bool uploadExisting,
    DeviceTag? deviceTag,
  }) async {
    try {
      return await _exclusive(
        () =>
            _add(folder, uploadExisting: uploadExisting, deviceTag: deviceTag),
      );
    } on Object {
      // Keeps the access while a Watched Folder uses it.
      await _releaseFolder(folder.uri);
      rethrow;
    }
  }

  Future<WatchedFolder> _add(
    PickedFolder folder, {
    required bool uploadExisting,
    required DeviceTag? deviceTag,
  }) async {
    final state = await _store.read();
    final existing = state.folders.where((f) => f.uri == folder.uri);
    if (existing.isNotEmpty) return existing.first;

    final entries = await _listPicked(folder);
    final added = WatchedFolder(
      id: _newId(state),
      uri: folder.uri,
      name: folder.name,
      deviceTag: deviceTag,
    );
    await _store.update(
      (state) => state.copyWith(
        folders: [...state.folders, added],
        declined: uploadExisting || entries.isEmpty
            ? null
            : {
                ...state.declined,
                added.id: {for (final e in entries) e.path: _stampOf(e)},
              },
      ),
    );
    if (uploadExisting) {
      await _sync(added.id);
    } else {
      await _setAside(added, entries);
    }
    return (await _store.read()).byId(added.id) ?? added;
  }

  /// Stops watching the folder [folderId] and forgets its path cache. Its
  /// files already in the queue are still sent, on the networks it allowed
  /// ([WatchedFolderState.idsAllowingMetered]). The
  /// upload record stays: adding the folder again uploads nothing the
  /// Account already uploaded. The access to the folder is given up unless
  /// a Watched Folder of any Account still uses it.
  Future<void> remove(String folderId) => _exclusive(() async {
    final removed = (await _store.read()).byId(folderId);
    if (removed == null) return;
    await _store.update((state) => state.withoutFolder(folderId));
    await _releaseFolder(removed.uri);
  });

  /// Lets the folder [folderId] upload on metered networks, such as
  /// mobile data, or keeps it to unmetered ones.
  Future<void> setAllowMetered(String folderId, {required bool allow}) =>
      _updateFolder(folderId, (f) => f.copyWith(allowMetered: allow));

  /// Sets the tag the uploads from the folder [folderId] carry, or switches
  /// it off with null. Files waiting to be sent carry the tag it has when
  /// they are sent.
  Future<void> setDeviceTag(String folderId, DeviceTag? tag) => _updateFolder(
    folderId,
    (f) => tag == null
        ? f.copyWith(clearDeviceTag: true)
        : f.copyWith(deviceTag: tag),
  );

  /// Sends the files the folder [folderId] queues from now on to
  /// [library], or back to the Account's upload Library with null. Files
  /// already queued keep the Library they were queued with.
  Future<void> setLibrary(String folderId, UploadLibrary? library) =>
      _updateFolder(
        folderId,
        (f) => library == null
            ? f.copyWith(clearLibrary: true, libraryAlerted: false)
            : f.copyWith(library: library, libraryAlerted: false),
      );

  /// Pauses the folder [folderId], keeping its setup, or resumes it. Resuming
  /// also clears a pause the app made (lost upload Capabilities, a rejected
  /// credential): the user resumes once that is fixed. A folder that is not
  /// reachable needs [restoreAccess] instead.
  Future<void> setPaused(String folderId, {required bool paused}) =>
      _updateFolder(
        folderId,
        (f) => switch (f.problem) {
          WatchedFolderProblem.notReachable => f.copyWith(paused: paused),
          _ when paused => f.copyWith(paused: true),
          _ => f.copyWith(paused: false, clearProblem: true),
        },
      );

  /// Syncs the folder [folderId] again once the user granted its access
  /// again. Its upload record and path cache stay, so nothing it uploaded
  /// before is uploaded again.
  Future<void> restoreAccess(String folderId) => _updateFolder(
    folderId,
    (f) => f.problem == WatchedFolderProblem.notReachable
        ? f.copyWith(clearProblem: true)
        : f,
  );

  /// Stops syncing every folder of the Account that syncs for [problem],
  /// such as lost upload Capabilities. A folder the user paused stays
  /// paused by them: once resumed, the next run finds the problem again if
  /// it is still there. True when a folder was syncing until now: the user
  /// is told once.
  Future<bool> pauseFor(WatchedFolderProblem problem) async {
    var paused = false;
    await _store.update((state) {
      paused = state.folders.any((f) => f.active);
      return state.copyWith(
        folders: [
          for (final f in state.folders)
            f.active ? f.copyWith(problem: problem) : f,
        ],
      );
    });
    return paused;
  }

  Future<void> _updateFolder(
    String folderId,
    WatchedFolder Function(WatchedFolder folder) change,
  ) => _store.update((state) => state.updateFolder(folderId, change));

  /// Looks through every Watched Folder of the Account once, or only
  /// [folderId], and queues each file the Account has not uploaded yet.
  ///
  /// On a [metered] network, folders that wait for an unmetered one are
  /// left out. Past [deadline] no further file is read, nor is the
  /// Instance asked about more: the files found and asked about so far
  /// are queued, and the path cache keeps what was read, so the next sync
  /// goes on from there. The same holds when the lookup says the Account
  /// may not upload now ([InstanceFileLookup.held] is null). A folder's
  /// last sync time moves only once all of its files were looked at.
  Future<WatchedFolderSyncResult> sync({
    String? folderId,
    bool metered = false,
    DateTime? deadline,
  }) => _exclusive(() => _sync(folderId, metered: metered, deadline: deadline));

  Future<WatchedFolderSyncResult> _sync(
    String? only, {
    bool metered = false,
    DateTime? deadline,
  }) async {
    final state = await _store.read();
    final known = {...state.uploaded, ...await _queue.queuedHashes()};
    final files = <(UploadFile, UploadOrigin)>[];
    final unreachable = <String>{};
    final waiting = <String>{};
    final lookedThrough = <String>{};
    final declined = <String>{};
    var complete = true;

    // Folders with declined files not in the upload record yet come first,
    // so a copy of one elsewhere is known before the time runs out.
    bool hasDeclined(WatchedFolder f) =>
        state.declined[f.id]?.isNotEmpty ?? false;
    for (final folder in [
      ...state.folders.where(hasDeclined),
      ...state.folders.where((f) => !hasDeclined(f)),
    ]) {
      if (only != null && folder.id != only) continue;
      if (!folder.active) continue;
      if (metered && !folder.allowMetered) {
        waiting.add(folder.id);
        continue;
      }
      if (!complete) break;
      final hashed = await _hashFolder(folder, state, deadline: deadline);
      if (hashed == null) {
        unreachable.add(folder.id);
        await _markNotReachable(folder);
        continue;
      }
      if (hashed.complete) {
        lookedThrough.add(folder.id);
      } else {
        complete = false;
      }
      declined.addAll(hashed.declined);
      for (final (entry, sha256) in hashed.files) {
        if (!known.add(sha256)) continue;
        files.add((
          _uploadFile(entry),
          UploadOrigin(
            folderId: folder.id,
            folderName: folder.name,
            sha256: sha256,
          ),
        ));
      }
    }

    // Only now: a copy may lie in a folder looked through before.
    files.removeWhere((f) => declined.contains(f.$2.sha256));
    final notAsked = await _leaveOutHeld(files, deadline: deadline);
    if (notAsked.isNotEmpty) complete = false;
    // Read again: meanwhile the user may have taken a file out of the queue
    // or changed a folder's Library, and the background run may have sent
    // a file.
    final now = await _store.read();
    files.removeWhere((f) => now.uploaded.contains(f.$2.sha256));
    await _queue.removeLost(now.uploaded);
    if (files.isNotEmpty) {
      final queued = await _queue.enqueue(
        files,
        libraries: {for (final f in now.folders) f.id: ?f.library},
      );
      if (!queued) {
        return WatchedFolderSyncResult(
          unreachable: unreachable,
          waitingForUnmetered: waiting,
          complete: false,
          accountLeft: true,
        );
      }
    }
    await _markSynced(lookedThrough.difference(notAsked));
    return WatchedFolderSyncResult(
      queued: files.length,
      unreachable: unreachable,
      waitingForUnmetered: waiting,
      complete: complete,
    );
  }

  /// Stops syncing [folder], which can no longer be read, and tells the
  /// user once: later syncs skip it until its access is granted again.
  Future<void> _markNotReachable(WatchedFolder folder) async {
    await _updateFolder(
      folder.id,
      (f) => f.copyWith(problem: WatchedFolderProblem.notReachable),
    );
    try {
      await _alerts?.notReachable(folder);
    } on Object {
      // The folder row says it too.
    }
  }

  /// How many new files the Instance is asked about at once, between two
  /// looks at the deadline.
  static const lookupPortion = 100;

  /// Takes the files the Instance already holds out of [files] and puts
  /// their hashes in the upload record; the MD5 is read only for
  /// Paperless-ngx 2.x, which needs it. Past [deadline], or once the
  /// lookup says the Account may not upload now, it asks no further and
  /// takes out the files it did not ask about, so they are not uploaded
  /// unasked: the next sync asks. Returns the ids of the folders of those
  /// files; empty when every file was asked about.
  Future<Set<String>> _leaveOutHeld(
    List<(UploadFile, UploadOrigin)> files, {
    DateTime? deadline,
  }) async {
    final lookup = _lookup;
    if (lookup == null || files.isEmpty) return const {};
    final held = <String>{};
    var asked = 0;
    while (asked < files.length) {
      if (deadline != null && !_now().isBefore(deadline)) break;
      final portion = files.skip(asked).take(lookupPortion).toList();
      final answer = await lookup.held([
        for (final (file, origin) in portion)
          FileChecksums(
            sha256: origin.sha256,
            md5: () async => '${await md5.bind(file.openRead()).first}',
          ),
      ]);
      if (answer == null) break;
      held.addAll(answer);
      asked += portion.length;
    }
    final notAsked = {for (final (_, o) in files.skip(asked)) o.folderId};
    files.removeRange(asked, files.length);
    files.removeWhere((f) => held.contains(f.$2.sha256));
    if (held.isNotEmpty) {
      await _store.update(
        (state) => state.copyWith(uploaded: {...state.uploaded, ...held}),
      );
    }
    return notAsked;
  }

  /// Sets the last sync time of the folders [folderIds] to now.
  Future<void> _markSynced(Set<String> folderIds) async {
    if (folderIds.isEmpty) return;
    final at = _now();
    await _store.update(
      (state) => state.copyWith(
        folders: [
          for (final f in state.folders)
            folderIds.contains(f.id) ? f.synced(at) : f,
        ],
      ),
    );
  }

  /// Puts the hashes of [entries], the files the user declined when adding
  /// [folder], in the upload record. Later syncs do so for those that cannot
  /// be read now.
  Future<void> _setAside(
    WatchedFolder folder,
    List<FolderEntry> entries,
  ) async {
    await _hashFolder(folder, await _store.read(), listed: entries);
    await _markSynced({folder.id});
  }

  static FileStamp _stampOf(FolderEntry entry) =>
      FileStamp(size: entry.size, lastModified: entry.lastModified);

  /// Which of [entries] are files of [declined]: the path each has now, with
  /// the path it was declined at. A file moved or renamed since is known by
  /// its size and last modified time; one whose size or time changed at its
  /// place has new content and is no longer declined.
  static Map<String, String> _stillDeclined(
    List<FolderEntry> entries,
    Map<String, FileStamp> declined,
  ) {
    if (declined.isEmpty) return const {};
    final found = {
      for (final e in entries)
        if (declined[e.path] == _stampOf(e)) e.path: e.path,
    };
    final moved = <FileStamp, List<String>>{};
    for (final MapEntry(key: path, value: stamp) in declined.entries) {
      // Without a time, the size alone does not tell a moved file.
      if (found.containsKey(path) || stamp.lastModified == 0) continue;
      (moved[stamp] ??= []).add(path);
    }
    for (final e in entries) {
      if (found.containsKey(e.path)) continue;
      final from = moved[_stampOf(e)];
      if (from != null && from.isNotEmpty) found[e.path] = from.removeLast();
    }
    return found;
  }

  /// The hash of each uploadable file in [folder], read only where the
  /// path cache has no hash for its size and time; null when the folder
  /// cannot be read. Keeps the path cache of the files seen; once every
  /// file was seen, it drops the files gone from the folder.
  ///
  /// The files among them the user declined when adding the folder are read
  /// first and enter the upload record; their hashes are `declined` in the
  /// result.
  ///
  /// Past [deadline] it reads no further file, and the result is not
  /// complete. [listed] are the folder's uploadable files when it was just
  /// listed.
  Future<
    ({List<(FolderEntry, String)> files, Set<String> declined, bool complete})?
  >
  _hashFolder(
    WatchedFolder folder,
    WatchedFolderState state, {
    DateTime? deadline,
    List<FolderEntry>? listed,
  }) async {
    final List<FolderEntry> entries;
    try {
      entries = listed ?? _uploadable(await _folders.list(folder.uri));
    } on FolderNotReachable {
      return null;
    }
    final cached = state.pathCache[folder.id] ?? const {};
    final stillDeclined = _stillDeclined(
      entries,
      state.declined[folder.id] ?? const {},
    );
    final declinedHashes = <String>{};
    final recorded = <String>{};
    final cache = <String, CachedHash>{};
    final hashed = <(FolderEntry, String)>[];
    var complete = true;
    bool isDeclined(FolderEntry e) => stillDeclined.containsKey(e.path);
    for (final entry in [
      ...entries.where(isDeclined),
      ...entries.where((e) => !isDeclined(e)),
    ]) {
      final known = cached[entry.path];
      String hash;
      if (known != null && known.matches(entry.size, entry.lastModified)) {
        hash = known.sha256;
      } else if (deadline != null && !_now().isBefore(deadline)) {
        complete = false;
        continue;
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
      if (stillDeclined[entry.path] case final declinedAt?) {
        declinedHashes.add(hash);
        recorded.add(declinedAt);
      }
    }
    await _store.update((state) {
      if (state.byId(folder.id) == null) return state;
      final left = {
        for (final MapEntry(:key, :value)
            in (state.declined[folder.id] ?? const <String, FileStamp>{})
                .entries)
          if (!recorded.contains(key)) key: value,
      };
      return state.copyWith(
        uploaded: {...state.uploaded, ...declinedHashes},
        declined: left.isEmpty
            ? ({...state.declined}..remove(folder.id))
            : {...state.declined, folder.id: left},
        pathCache: {
          ...state.pathCache,
          // The files not read yet keep what the cache knew of them.
          folder.id: complete ? cache : {...cached, ...cache},
        },
      );
    });
    return (files: hashed, declined: declinedHashes, complete: complete);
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
