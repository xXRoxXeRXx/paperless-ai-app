import 'dart:async';

import 'dart:convert';
import 'dart:typed_data';

import 'package:paperless_ai/core/upload/folder_access.dart';

/// One file of a [FakeFolderAccess] tree.
class FakeFolderFile {
  FakeFolderFile(this.bytes, {this.lastModified = 1});

  Uint8List bytes;
  int lastModified;
}

/// Folders on a pretend device, as the system folder picker and the
/// Storage Access Framework hand them out (device seam).
///
/// Each folder is a tree URI with its files by path below it (`a/b.pdf`),
/// subfolders included. A test adds, moves, changes and deletes files
/// there, and takes the app's access away with [revoke].
class FakeFolderAccess implements FolderAccess {
  /// The files of each folder by tree URI, then by path.
  final Map<String, Map<String, FakeFolderFile>> trees = {};

  /// The names of the folders, by tree URI.
  final Map<String, String> names = {};

  /// The tree URIs the app holds a permission for.
  final Set<String> granted = {};

  /// What the next [pick] returns: a tree URI of [trees], or null for a
  /// cancelled picker.
  String? nextPick;

  /// When set, the picker stays open until it completes.
  Completer<void>? holdPick;

  /// Where each [pick] opened the picker: the given folder, or null.
  final List<String?> pickedAt = [];

  /// When set, reading a file waits until it completes; [readHeld]
  /// completes once a read waits.
  Completer<void>? holdRead;
  Completer<void> readHeld = Completer<void>();

  /// The entry URIs of files that are listed but cannot be read.
  final Set<String> unreadable = {};

  /// When set, [list] throws it, as a documents provider that fails does.
  Object? listError;

  /// How often each file was read, by its entry URI.
  final Map<String, int> reads = {};

  /// Every tree URI given back with [release], in order.
  final List<String> released = [];

  /// A folder named [name] at `content://tree/<name>` holding [files] (path
  /// to text content); returns its tree URI.
  String addFolder(String name, [Map<String, String> files = const {}]) {
    final uri = 'content://tree/$name';
    names[uri] = name;
    trees[uri] = {
      for (final MapEntry(:key, :value) in files.entries)
        key: FakeFolderFile(_bytes(value)),
    };
    return uri;
  }

  /// Puts a file with [content] at [path] in the folder [uri], replacing
  /// one there, with a newer last modified time.
  void write(String uri, String path, String content) {
    final existing = trees[uri]![path];
    trees[uri]![path] = FakeFolderFile(
      _bytes(content),
      lastModified: (existing?.lastModified ?? 0) + 1,
    );
  }

  /// Moves the file at [from] to [to] in the folder [uri], unchanged.
  void move(String uri, String from, String to) =>
      trees[uri]![to] = trees[uri]!.remove(from)!;

  void delete(String uri, String path) => trees[uri]!.remove(path);

  /// Takes the app's access to the folder [uri] away, as the user can in
  /// the system settings.
  void revoke(String uri) => granted.remove(uri);

  static Uint8List _bytes(String content) =>
      Uint8List.fromList(utf8.encode(content));

  @override
  Future<PickedFolder?> pick({String? initialUri}) async {
    pickedAt.add(initialUri);
    await holdPick?.future;
    final uri = nextPick;
    if (uri == null) return null;
    granted.add(uri);
    return PickedFolder(uri: uri, name: names[uri]!);
  }

  @override
  Future<bool> isAccessible(String uri) async =>
      granted.contains(uri) && trees.containsKey(uri);

  @override
  Future<List<FolderEntry>> list(String uri) async {
    if (listError case final error?) throw error;
    if (!await isAccessible(uri)) throw const FolderNotReachable();
    return [
      for (final MapEntry(key: path, value: file) in trees[uri]!.entries)
        FolderEntry(
          uri: '$uri/document/$path',
          path: path,
          size: file.bytes.length,
          lastModified: file.lastModified,
        ),
    ];
  }

  @override
  Stream<List<int>> openRead(FolderEntry entry) async* {
    final (uri, path) = _split(entry.uri);
    final files = granted.contains(uri) ? trees[uri] : null;
    final file = files == null ? null : files[path];
    if (file == null || unreadable.contains(entry.uri)) {
      throw const FolderNotReachable();
    }
    if (holdRead case final hold?) {
      if (!readHeld.isCompleted) readHeld.complete();
      await hold.future;
    }
    reads[entry.uri] = (reads[entry.uri] ?? 0) + 1;
    yield file.bytes;
  }

  @override
  Future<void> release(String uri) async {
    released.add(uri);
    granted.remove(uri);
  }

  static (String, String) _split(String entryUri) {
    final at = entryUri.indexOf('/document/');
    return (
      entryUri.substring(0, at),
      entryUri.substring(at + '/document/'.length),
    );
  }
}
