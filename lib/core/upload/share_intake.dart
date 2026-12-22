import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_foundation/path_provider_foundation.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'upload_file.dart';

/// One share arriving from another app: the files that could be read and how
/// many were missing or unreadable.
class SharedBatch {
  const SharedBatch({this.files = const [], this.skipped = 0});

  static const empty = SharedBatch();

  final List<UploadFile> files;
  final int skipped;

  bool get isEmpty => files.isEmpty && skipped == 0;
}

/// Files other apps send to this app through the system share menu
/// (device seam).
abstract interface class ShareIntake {
  /// The files shared while the app was not running, which started it.
  /// Empty when it was started some other way, or where [sharedFiles]
  /// hands out that share too. Each share is handed out once.
  Future<SharedBatch> initialFiles();

  /// Files shared while the app runs, one batch per share.
  Stream<SharedBatch> get sharedFiles;

  /// Lets go of [files] once they are staged or dropped: deletes the copies
  /// made for them where this intake made any.
  Future<void> release(List<UploadFile> files);
}

/// [ShareIntake] with the iOS Share Extension, through
/// receive_sharing_intent. The extension has already copied each shared file
/// into the App Group container, under its own name; only a file directly in
/// there is taken, as any other path did not come from a share. Android uses
/// [AndroidShareIntake].
///
/// Each copy taken is moved into a folder of its own ([takenFolder]), so a
/// later share of a file with the same name neither replaces it nor loses
/// its own copy to [release]. Copies an earlier run left behind are deleted
/// by [initialFiles].
class DeviceShareIntake implements ShareIntake {
  DeviceShareIntake({
    this._getInitialMedia,
    this._getMediaStream,
    this._reset,
    this._sharedFilesRoot,
    this._now = DateTime.now,
  });

  /// The folder in the App Group container that holds the copies taken.
  @visibleForTesting
  static const takenFolder = 'shared_intake';

  /// How old a copy not taken must be to count as left behind: a younger
  /// one may belong to a share the extension is just handing over.
  static const _leftoverAge = Duration(minutes: 1);

  /// The App Group the app shares with its Share Extension
  /// (`Runner.entitlements`); receive_sharing_intent's default for the
  /// app's bundle identifier.
  static const appGroup = 'group.io.github.xxroxxerxx.paperlessAi';

  final Future<List<SharedMediaFile>> Function()? _getInitialMedia;
  final Stream<List<SharedMediaFile>> Function()? _getMediaStream;
  final Future<void> Function()? _reset;
  final Future<String?> Function()? _sharedFilesRoot;
  final DateTime Function() _now;

  /// The copy each handed-out file was read from.
  final _copies = Expando<String>('share copy');

  /// Completes once the copies an earlier run had taken are deleted; none
  /// is taken before.
  late final Future<void> _earlierRunCleared = _clearEarlierRun();

  ReceiveSharingIntent get _plugin => ReceiveSharingIntent.instance;

  @override
  Future<SharedBatch> initialFiles() async {
    final shared = await (_getInitialMedia ?? _plugin.getInitialMedia)();
    // Marks the share as handled, so it does not come back on next start.
    unawaited((_reset ?? _plugin.reset)());
    // Moves the copies of this share away before the rest is deleted.
    final batch = await _toSharedBatch(shared);
    await _earlierRunCleared;
    await _deleteLeftovers();
    return batch;
  }

  @override
  Stream<SharedBatch> get sharedFiles =>
      (_getMediaStream ?? _plugin.getMediaStream)().asyncMap(_toSharedBatch);

  /// Deletes the folder of each file's copy.
  @override
  Future<void> release(List<UploadFile> files) async {
    for (final file in files) {
      final path = _copies[file];
      if (path == null) continue;
      _copies[file] = null;
      try {
        await File(path).parent.delete(recursive: true);
      } on FileSystemException {
        // Gone already; the next start clears whatever is left.
      }
    }
  }

  static Future<String?> _defaultRoot() =>
      PathProviderFoundation().getContainerPath(appGroupIdentifier: appGroup);

  /// The App Group container with links resolved; null when there is none.
  Future<String?> _root() async {
    try {
      final root = await (_sharedFilesRoot ?? _defaultRoot)();
      return root == null ? null : await Directory(root).resolveSymbolicLinks();
    } on Exception {
      return null;
    }
  }

  Future<void> _clearEarlierRun() async {
    final root = await _root();
    if (root == null) return;
    try {
      await Directory('$root/$takenFolder').delete(recursive: true);
    } on FileSystemException {
      // Nothing was left, or the next start tries again.
    }
  }

  /// Deletes the copies in the App Group container that no share took. They
  /// lie directly in it; its folders and hidden files are the system's.
  Future<void> _deleteLeftovers() async {
    final root = await _root();
    if (root == null) return;
    final before = _now().subtract(_leftoverAge);
    try {
      await for (final entry in Directory(root).list(followLinks: false)) {
        if (entry is! File || entry.uri.pathSegments.last.startsWith('.')) {
          continue;
        }
        try {
          // Not `modified`, which a copy keeps from the original.
          if ((await entry.stat()).changed.isBefore(before)) {
            await entry.delete();
          }
        } on FileSystemException {
          // The next start tries again.
        }
      }
    } on FileSystemException {
      // The next start tries again.
    }
  }

  /// Moves the copy at [path] into a folder of its own and returns its new
  /// path. Throws a [FileSystemException] when it does not lie directly in
  /// [root] or cannot be moved.
  Future<String> _take(String path, String root) async {
    final copy = File(await File(path).resolveSymbolicLinks());
    if (copy.parent.path != root) {
      throw const FileSystemException('Not a shared file');
    }
    final taken = await Directory('$root/$takenFolder').create();
    final folder = await taken.createTemp();
    try {
      final name = copy.uri.pathSegments.last;
      return (await copy.rename('${folder.path}/$name')).path;
    } on FileSystemException {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  Future<SharedBatch> _toSharedBatch(List<SharedMediaFile> shared) async {
    final files = <UploadFile>[];
    var skipped = 0;
    String? root;
    var rootRead = false;
    for (final file in shared) {
      if (!_isFile(file)) continue;
      if (!rootRead) {
        rootRead = true;
        root = await _root();
        await _earlierRunCleared;
      }
      if (root == null) {
        skipped++;
        continue;
      }
      try {
        final path = await _take(file.path, root);
        final taken = await UploadFile.fromPath(
          path,
          mimeType: _mimeTypeOf(file),
        );
        _copies[taken] = path;
        files.add(taken);
      } on FileSystemException {
        skipped++;
      }
    }
    return SharedBatch(files: files, skipped: skipped);
  }

  /// Whether [file] is a file rather than a link or a text snippet. A text
  /// file may arrive as text, with the path of its copy in place of the
  /// text.
  static bool _isFile(SharedMediaFile file) => switch (file.type) {
    SharedMediaType.image || SharedMediaType.file => true,
    SharedMediaType.text => _isCopiedFile(File(file.path)),
    _ => false,
  };

  static bool _isCopiedFile(File copy) => copy.isAbsolute && copy.existsSync();

  /// The type by the file's extension; else what the sending app said.
  static String? _mimeTypeOf(SharedMediaFile file) =>
      UploadFile.mimeTypeFor(file.path) ?? file.mimeType;
}

/// The folder under the Android cache directory that holds the copies of
/// shared files. Paired with `SharedFileIntake.FOLDER` in MainActivity's
/// package.
const androidShareFolder = 'shared_intake';

/// [ShareIntake] with Android share and "Open with" intents.
///
/// MainActivity takes these intents before receive_sharing_intent can, and
/// copies their files off the main thread into the share folder
/// (`SharedFileIntake`). Every batch, also the one that started the app,
/// arrives on [sharedFiles]; the native side keeps it until this listens,
/// so [initialFiles] is always empty. Only a file inside the share folder is
/// taken: any other path did not come from a share. [release] deletes a
/// file's copy, which otherwise stays until the app starts again.
class AndroidShareIntake implements ShareIntake {
  AndroidShareIntake({this._events, this._sharedFilesRoot});

  static const _channel = EventChannel('paperless_ai/shared_files');

  final Stream<Object?> Function()? _events;
  final Future<String> Function()? _sharedFilesRoot;

  /// The copy each handed-out file was read from.
  final _copies = Expando<String>('share copy');

  @override
  Future<SharedBatch> initialFiles() async => SharedBatch.empty;

  @override
  Stream<SharedBatch> get sharedFiles =>
      (_events ?? _channel.receiveBroadcastStream)().asyncMap(_toSharedBatch);

  /// Deletes the folder of each file's copy (`<batch>/<index>`), and its
  /// batch folder once that is empty.
  @override
  Future<void> release(List<UploadFile> files) async {
    for (final file in files) {
      final path = _copies[file];
      if (path == null) continue;
      _copies[file] = null;
      final folder = File(path).parent;
      try {
        await folder.delete(recursive: true);
        final batch = folder.parent;
        if (await batch.list().isEmpty) await batch.delete();
      } on FileSystemException {
        // Gone already; the next start clears whatever is left.
      }
    }
  }

  static Future<String> _defaultRoot() async {
    final cache = await getTemporaryDirectory();
    return '${cache.path}/$androidShareFolder';
  }

  /// A batch from the native side: `files`, each with a `path` and a
  /// `mimeType`, and how many files it `skipped`.
  Future<SharedBatch> _toSharedBatch(Object? event) async {
    if (event is! Map) return SharedBatch.empty;
    final reported = event['skipped'];
    var skipped = reported is int ? reported : 0;
    final entries = event['files'];
    if (entries is! List || entries.isEmpty) {
      return SharedBatch(skipped: skipped);
    }
    final root = await (_sharedFilesRoot ?? _defaultRoot)();
    final files = <UploadFile>[];
    for (final entry in entries) {
      final path = entry is Map ? entry['path'] : null;
      if (path is! String || !await _isInside(path, root)) {
        skipped++;
        continue;
      }
      final type = (entry as Map)['mimeType'];
      try {
        final file = await UploadFile.fromPath(
          path,
          mimeType:
              UploadFile.mimeTypeFor(path) ?? (type is String ? type : null),
        );
        _copies[file] = path;
        files.add(file);
      } on FileSystemException {
        skipped++;
      }
    }
    return SharedBatch(files: files, skipped: skipped);
  }
}

/// Whether [path], with links and `..` resolved, lies inside [root]. False
/// when either does not exist.
Future<bool> _isInside(String path, String root) async {
  try {
    final resolved = await File(path).resolveSymbolicLinks();
    final base = await Directory(root).resolveSymbolicLinks();
    final prefix = base.endsWith(Platform.pathSeparator)
        ? base
        : '$base${Platform.pathSeparator}';
    return resolved.startsWith(prefix);
  } on FileSystemException {
    return false;
  }
}

/// The app's [ShareIntake]. Override in tests with a fake.
final shareIntakeProvider = Provider<ShareIntake>(
  (ref) => Platform.isAndroid ? AndroidShareIntake() : DeviceShareIntake(),
);
