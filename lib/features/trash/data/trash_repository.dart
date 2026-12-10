import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import 'paperless_ai/paperless_ai_trash_repository.dart';
import 'paperless_ngx/paperless_ngx_trash_repository.dart';
import 'trashed_document.dart';

/// Reads and manages trashed Documents. One implementation per Instance
/// Type; permanent deletion also removes cached files from the [AppCache].
abstract interface class TrashRepository {
  /// The most trashed Documents one [fetchTrash] returns.
  static const maxLimit = 250;

  /// The trashed Documents the user may read, newest deletion first, at
  /// most [limit] of them, with the total in the Trash.
  Future<TrashPage> fetchTrash({int limit = maxLimit});

  /// Restores trashed Documents.
  Future<TrashActionResult> restore(List<int> ids);

  /// Permanently deletes trashed Documents on the Instance and removes
  /// their cached files and thumbnails from the device.
  Future<TrashActionResult> purge(List<int> ids);

  /// Empties the Trash: permanently deletes every Document in it the user
  /// may delete, also those beyond the page [fetchTrash] listed, and
  /// removes their cached files. An Instance that cannot empty its Trash
  /// as a whole purges [listedIds] instead.
  Future<TrashActionResult> emptyTrash({required List<int> listedIds});
}

/// The Trash repository for the current connection; null while disconnected.
final trashRepositoryProvider = Provider<TrashRepository?>((ref) {
  if (ref.watch(instanceClientProvider) case final client?) {
    return PaperlessAiTrashRepository(
      client: client,
      cache: ref.watch(appCacheProvider),
    );
  }
  if (ref.watch(paperlessNgxClientProvider) case final client?) {
    return PaperlessNgxTrashRepository(
      client: client,
      cache: ref.watch(appCacheProvider),
    );
  }
  return null;
});
