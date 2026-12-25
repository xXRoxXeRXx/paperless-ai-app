import 'package:flutter/foundation.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/instance/instance_client.dart';

/// Where the file and thumbnail of a Document are kept in the [AppCache].
/// The only place that knows their keys.
extension DocumentBinaryCache on AppCache {
  /// The key of the file of Document [id]. Stable: devices already hold
  /// files under it.
  static String fileKey(int id) => 'file/$id';

  /// The key of the thumbnail of Document [id]. Stable, like [fileKey].
  static String thumbnailKey(int id) => 'thumb/$id';

  /// Removes the cached file and thumbnail of Document [id].
  Future<void> removeDocumentBinaries(int id) async {
    await remove(fileKey(id));
    await remove(thumbnailKey(id));
  }

  /// Reads the file and thumbnail of Document [id] again from the Instance
  /// into the cache, in place of the old ones. Returns the file, or null
  /// when it could not be read or kept; what is missing then is read again
  /// when next opened or shown. Never fails for a failed fetch.
  Future<Uint8List?> refreshDocumentBinaries(
    int id, {
    required Future<InstanceBinary> Function() fetchFile,
    required Future<InstanceBinary> Function() fetchThumbnail,
  }) async {
    await removeDocumentBinaries(id);
    final Uint8List file;
    try {
      file = (await fetchFile()).bytes;
      await write(fileKey(id), file);
    } on Object {
      // Read again when next opened.
      return null;
    }
    try {
      await write(thumbnailKey(id), (await fetchThumbnail()).bytes);
    } on Object {
      // Read again when next shown.
    }
    return file;
  }

  /// Keeps [bytes], just read from the Instance, as the file of Document
  /// [id]. When another file was cached, its thumbnail goes too, to be
  /// read again when next shown. Never fails: a full or broken storage must
  /// not keep the caller from using [bytes].
  Future<void> replaceDocumentFile(int id, Uint8List bytes) async {
    try {
      final cached = await read(fileKey(id));
      if (cached != null && listEquals(cached, bytes)) return;
      if (cached != null) await removeDocumentBinaries(id);
      await write(fileKey(id), bytes);
    } on Object {
      // Read from the Instance again when next opened.
    }
  }

  /// The cached file of Document [id]; null when there is none or it cannot
  /// be read.
  Future<Uint8List?> readDocumentFile(int id) async {
    try {
      return await read(fileKey(id));
    } on Object {
      return null;
    }
  }

  /// Removes the cached thumbnail of Document [id], to be read again when
  /// next shown. Never fails.
  Future<void> removeDocumentThumbnail(int id) async {
    try {
      await remove(thumbnailKey(id));
    } on Object {
      // The old thumbnail stays.
    }
  }

  /// The bytes cached under [key], or kept offline for a pinned Document
  /// ([readPinned]), or else those [fetch] gets from the Instance, which are
  /// then cached. The content type is known only for bytes that came from
  /// the Instance.
  Future<({Uint8List bytes, String? contentType})> readThrough(
    String key, {
    required Future<InstanceBinary> Function() fetch,
    Future<Uint8List?>? Function()? readPinned,
  }) async {
    final cached = await read(key);
    if (cached != null) return (bytes: cached, contentType: null);
    final pinned = await readPinned?.call();
    if (pinned != null) return (bytes: pinned, contentType: null);
    final file = await fetch();
    await write(key, file.bytes);
    return (bytes: file.bytes, contentType: file.contentType);
  }
}
