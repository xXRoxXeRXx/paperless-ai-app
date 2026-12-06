import '../../../core/cache/app_cache.dart';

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
}
