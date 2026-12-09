import 'dart:typed_data';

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
