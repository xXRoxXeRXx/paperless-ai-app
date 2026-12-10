import '../../../../core/cache/app_cache.dart';
import '../../../../core/instance/instance_client.dart';
import '../../../documents/data/document_binary_cache.dart';
import '../../../documents/data/paperless_ai/paperless_ai_documents_json.dart';
import '../trash_repository.dart';
import '../trashed_document.dart';

/// [TrashRepository] of a Paperless-AI Instance (Built-in Archive), through
/// [InstanceClient].
class PaperlessAiTrashRepository implements TrashRepository {
  PaperlessAiTrashRepository({required this._client, required this._cache});

  final InstanceClient _client;
  final AppCache _cache;

  /// `GET /api/trash`. It reports no total, so the total is what it lists.
  @override
  Future<TrashPage> fetchTrash({int limit = TrashRepository.maxLimit}) async {
    final json = await _client.getJson(
      '/api/trash',
      query: {'limit': '$limit'},
    );
    final items = [
      if (json is List)
        for (final item in json) ?parsePaperlessAiTrashedDocument(item),
    ];
    return TrashPage(items: items, total: items.length);
  }

  /// `POST /api/documents/bulk` (`action: 'restore'`): back into their
  /// Libraries.
  @override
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

  /// `POST /api/trash/purge`.
  @override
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

  /// Paperless-AI purges by id only: [purge] of [listedIds].
  @override
  Future<TrashActionResult> emptyTrash({required List<int> listedIds}) =>
      purge(listedIds);

  static TrashActionResult _parseActionResult(List<int> ids, Object? json) {
    final failed = <TrashActionFailure>[];
    if (json is Map && json['failed'] is List) {
      for (final item in json['failed'] as List) {
        final parsed = _parseFailure(item);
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

  static TrashActionFailure? _parseFailure(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final error = json['error'];
    if (id is! int) return null;
    return TrashActionFailure(id: id, error: error is String ? error : '');
  }
}

/// One row of `GET /api/trash`; null when it has no valid Document id.
TrashedDocument? parsePaperlessAiTrashedDocument(Object? json) {
  if (json is! Map) return null;
  final document = parsePaperlessAiDocumentRow(json);
  if (document == null) return null;
  final deletedBy = json['deletedBy'];
  return TrashedDocument(
    document: document,
    deletedAt: _parseTimestamp(json['deletedAt']),
    deletedBy: deletedBy is String && deletedBy.trim().isNotEmpty
        ? deletedBy.trim()
        : null,
    purgeAt: _parseTimestamp(json['purgeAt']),
  );
}

DateTime? _parseTimestamp(Object? value) {
  if (value is int) {
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal();
  }
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value)?.toLocal();
  }
  return null;
}
