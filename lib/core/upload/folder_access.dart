import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A folder tree the user granted the app access to in the system folder
/// picker.
class PickedFolder {
  const PickedFolder({required this.uri, required this.name});

  /// The tree URI the permission belongs to; it names the folder for good.
  final String uri;

  /// The folder's name, for display.
  final String name;
}

/// One file in a folder tree, at any depth.
class FolderEntry {
  const FolderEntry({
    required this.uri,
    required this.path,
    required this.size,
    required this.lastModified,
  });

  /// What opens the file for reading.
  final String uri;

  /// The path below the folder, its segments joined by `/`, for example
  /// `2026/12/Scan.pdf`.
  final String path;

  /// Size in bytes.
  final int size;

  /// Last modified, in milliseconds since the epoch; 0 when unknown.
  final int lastModified;

  /// The file's own name, the last segment of [path].
  String get name => path.split('/').last;

  /// Whether this file, or a folder it lies in, is hidden: its name starts
  /// with a dot.
  bool get isHidden => path.split('/').any((s) => s.startsWith('.'));
}

/// Thrown when a folder the app was granted can no longer be read: the
/// permission was revoked, the folder deleted or its storage removed.
class FolderNotReachable implements Exception {
  const FolderNotReachable([this.cause]);

  /// The unexpected failure behind it, for the app's log; null when the
  /// folder is simply gone or no longer granted.
  final Object? cause;
}

/// Lets the user pick a folder on the device, keeps the app's access to
/// it, and reads the files in it (device seam). The app never changes,
/// moves or deletes anything there.
abstract interface class FolderAccess {
  /// Opens the system folder picker, at the folder [initialUri] when given,
  /// and keeps read access to the chosen folder across restarts; null when
  /// the user cancelled.
  Future<PickedFolder?> pick({String? initialUri});

  /// Whether the folder [uri] is still there and readable.
  Future<bool> isAccessible(String uri);

  /// Every file in the folder [uri] and its subfolders, at any depth.
  /// Throws [FolderNotReachable] when the folder cannot be read.
  Future<List<FolderEntry>> list(String uri);

  /// The bytes of the file [entry], from the start. The stream errors with
  /// [FolderNotReachable] when the file cannot be read.
  Stream<List<int>> openRead(FolderEntry entry);

  /// Gives up the access to the folder [uri]; nothing happens when the app
  /// has none.
  Future<void> release(String uri);
}

/// [FolderAccess] through the Storage Access Framework on Android, over
/// the `paperless_ai/folder_access` channel of the `paperless_device`
/// plugin (packages/paperless_device), so the background run has it too.
/// The app holds a persisted read permission per folder; it needs no
/// access to all files. Other platforms have no folders to offer.
class DeviceFolderAccess implements FolderAccess {
  const DeviceFolderAccess();

  static const _channel = MethodChannel('paperless_ai/folder_access');

  /// Bytes read per call while a file is streamed.
  static const _chunkSize = 256 * 1024;

  @override
  Future<PickedFolder?> pick({String? initialUri}) async {
    final picked = await _channel.invokeMapMethod<String, Object?>(
      'pick',
      initialUri,
    );
    if (picked case {'uri': final String uri, 'name': final String name}) {
      return PickedFolder(uri: uri, name: name);
    }
    return null;
  }

  @override
  Future<bool> isAccessible(String uri) async {
    try {
      return await _channel.invokeMethod<bool>('isAccessible', uri) ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<List<FolderEntry>> list(String uri) async {
    final List<Object?> entries;
    try {
      entries = await _channel.invokeListMethod<Object?>('list', uri) ?? [];
    } on PlatformException catch (e) {
      throw _notReachableOr(e);
    }
    return [
      for (final entry in entries)
        if (entry case {
          'uri': final String uri,
          'path': final String path,
          'size': final int size,
          'lastModified': final int lastModified,
        })
          FolderEntry(
            uri: uri,
            path: path,
            size: size,
            lastModified: lastModified,
          ),
    ];
  }

  @override
  Stream<List<int>> openRead(FolderEntry entry) async* {
    final int handle;
    try {
      handle = (await _channel.invokeMethod<int>('open', entry.uri))!;
    } on PlatformException catch (e) {
      throw _notReachableOr(e);
    }
    try {
      while (true) {
        final Uint8List? chunk;
        try {
          chunk = await _channel.invokeMethod<Uint8List>('read', {
            'handle': handle,
            'length': _chunkSize,
          });
        } on PlatformException catch (e) {
          throw _notReachableOr(e);
        }
        if (chunk == null) break;
        yield chunk;
      }
    } finally {
      unawaited(_channel.invokeMethod<void>('close', handle));
    }
  }

  /// [FolderNotReachable] for a folder or file that cannot be read; any
  /// other failure on the device side ([e] coded `FOLDER_ACCESS_FAILED`)
  /// stays as it is, so it reaches the app's log.
  static Object _notReachableOr(PlatformException e) =>
      e.code == 'FOLDER_ACCESS' ? const FolderNotReachable() : e;

  @override
  Future<void> release(String uri) async {
    try {
      await _channel.invokeMethod<void>('release', uri);
    } on PlatformException {
      // Already gone.
    }
  }
}

/// Whether the device can keep Watched Folders: Android only, since iOS
/// lets no app watch a folder in the background.
final watchedFoldersSupportedProvider = Provider<bool>(
  (ref) => defaultTargetPlatform == TargetPlatform.android,
);

/// The app's [FolderAccess]. Override in tests with a fake.
final folderAccessProvider = Provider<FolderAccess>(
  (ref) => const DeviceFolderAccess(),
);
