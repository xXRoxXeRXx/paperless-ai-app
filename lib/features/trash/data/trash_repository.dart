import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import 'paperless_ai/paperless_ai_trash_repository.dart';
import 'trashed_document.dart';

/// Reads and manages trashed Documents. One implementation per Instance
/// Type; permanent deletion also removes cached files from the [AppCache].
abstract interface class TrashRepository {
  /// The most trashed Documents one [fetchTrash] returns.
  static const maxLimit = 250;

  /// The trashed Documents the user may read, newest deletion first.
  Future<List<TrashedDocument>> fetchTrash({int limit = maxLimit});

  /// Restores trashed Documents.
  Future<TrashActionResult> restore(List<int> ids);

  /// Permanently deletes trashed Documents on the Instance and removes
  /// their cached files and thumbnails from the device.
  Future<TrashActionResult> purge(List<int> ids);
}

/// The Trash repository for the current connection; null while disconnected.
final trashRepositoryProvider = Provider<TrashRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return PaperlessAiTrashRepository(
    client: client,
    cache: ref.watch(appCacheProvider),
  );
});
