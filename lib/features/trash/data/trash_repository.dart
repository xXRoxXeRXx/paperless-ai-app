import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import '../../documents/data/document_binary_cache.dart';
import 'trashed_document.dart';

/// Reads and manages trashed Documents on the Instance via [InstanceClient]
/// and cleans up [AppCache] entries on permanent deletion.
class TrashRepository {
  TrashRepository({required this._client, required this._cache});

  /// Maximum number of trashed Documents `GET /api/trash` accepts per call.
  static const maxLimit = 250;

  final InstanceClient _client;
  final AppCache _cache;

  /// `GET /api/trash`: soft-deleted Documents the API Key may read, newest
  /// deletion first.
  Future<List<TrashedDocument>> fetchTrash({int limit = maxLimit}) async {
    final json = await _client.getJson(
      '/api/trash',
      query: {'limit': '$limit'},
    );
    return [
      if (json is List)
        for (final item in json) ?TrashedDocument.tryParse(item),
    ];
  }

  /// `POST /api/documents/bulk` (`action: 'restore'`): restores trashed
  /// Documents back into their Libraries.
  Future<TrashActionResult> restore(List<int> ids) async {
    if (ids.isEmpty) {
      return const TrashActionResult(succeeded: [], failed: []);
    }
    final json = await _client.postJson('/api/documents/bulk', {
      'ids': ids,
      'action': 'restore',
    });
    return _parseActionResult(ids, json);
  }

  /// `POST /api/trash/purge`: permanently deletes trashed Documents on the
  /// Instance and removes their cached files and thumbnails from the device.
  Future<TrashActionResult> purge(List<int> ids) async {
    if (ids.isEmpty) {
      return const TrashActionResult(succeeded: [], failed: []);
    }
    final json = await _client.postJson('/api/trash/purge', {'ids': ids});
    final result = _parseActionResult(ids, json);
    for (final id in result.succeeded) {
      await _cache.removeDocumentBinaries(id);
    }
    return result;
  }

  static TrashActionResult _parseActionResult(List<int> ids, Object? json) {
    final failed = <TrashActionFailure>[];
    if (json is Map && json['failed'] is List) {
      for (final item in json['failed'] as List) {
        final parsed = TrashActionFailure.tryParse(item);
        if (parsed != null) failed.add(parsed);
      }
    }
    final failedSet = {for (final f in failed) f.id};
    final succeeded = [
      for (final id in ids)
        if (!failedSet.contains(id)) id,
    ];
    return TrashActionResult(succeeded: succeeded, failed: failed);
  }
}

/// The Trash repository for the current connection; null while disconnected.
final trashRepositoryProvider = Provider<TrashRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return TrashRepository(client: client, cache: ref.watch(appCacheProvider));
});
