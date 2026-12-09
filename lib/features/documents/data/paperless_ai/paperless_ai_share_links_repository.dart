import '../../../../core/instance/cursor_page.dart';
import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../documents_repository.dart';
import '../share_link.dart';
import '../share_links_repository.dart';
import 'paperless_ai_documents_json.dart';

/// [ShareLinksRepository] of a Paperless-AI Instance (Built-in Archive).
class PaperlessAiShareLinksRepository implements ShareLinksRepository {
  const PaperlessAiShareLinksRepository(this._client);

  final InstanceClient _client;

  /// `GET /api/share-links`: across all Documents in Libraries the caller
  /// may edit (Paperless-AI 4.9.0+).
  @override
  Future<CursorPage<ShareLink>> fetchAllShareLinks({
    bool? expired,
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) => _client.getPage(
    '/api/share-links',
    parseItem: parsePaperlessAiShareLink,
    cursor: cursor,
    limit: limit,
    query: {if (expired != null) 'expired': '$expired'},
  );

  /// `GET /api/documents/<id>/share-links`.
  @override
  Future<List<ShareLink>> fetchShareLinks(int documentId) async {
    final json = await _client.getJson(
      '/api/documents/$documentId/share-links',
    );
    return [
      if (json is List)
        for (final item in json) ?parsePaperlessAiShareLink(item),
    ];
  }

  /// `POST /api/documents/<id>/share-links`.
  @override
  Future<ShareLink> createShareLink(
    int documentId, {
    int? expiresInDays,
    ShareLinkFileVersion fileVersion = ShareLinkFileVersion.archive,
  }) async {
    final link = parsePaperlessAiShareLink(
      await _client.postJson('/api/documents/$documentId/share-links', {
        if (expiresInDays != null)
          'expiresInDays': expiresInDays
        else
          'expiresAt': null,
        'fileVersion': fileVersion.name,
      }),
    );
    if (link == null) throw const NotPaperlessAiError();
    return link;
  }

  /// `DELETE /api/share-links/<id>`.
  @override
  Future<void> revokeShareLink(int id) =>
      _client.delete('/api/share-links/$id');
}
