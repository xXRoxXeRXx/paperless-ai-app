import '../../../../core/instance/cursor_page.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../documents_repository.dart';
import '../share_link.dart';
import '../share_links_repository.dart';

/// [ShareLinksRepository] of a Paperless-ngx Instance.
///
/// Paperless-ngx keeps no downloads, last access or creator of a link;
/// those stay null. A link's URL is `<Instance>/share/<slug>`.
class PaperlessNgxShareLinksRepository implements ShareLinksRepository {
  PaperlessNgxShareLinksRepository(this._client, {this._now = DateTime.now});

  final PaperlessNgxClient _client;
  final DateTime Function() _now;

  /// Every page of `GET /api/share_links/`, filtered by [expired] on the
  /// device and newest first, as one page. Titles come from 3.x's
  /// `document_title`, else from one `GET /api/documents/` for the
  /// Documents without one; a Document the user may not see keeps none.
  @override
  Future<CursorPage<ShareLink>> fetchAllShareLinks({
    bool? expired,
    String? cursor,
    int limit = DocumentsRepository.pageSize,
  }) async {
    final now = _now();
    final links = [
      for (final link in await _client.getAllPages(
        '/api/share_links/',
        parseItem: (json) => parsePaperlessNgxShareLink(
          json,
          baseUrl: _client.url.uri,
          now: now,
        ),
      ))
        if (expired == null || link.expired == expired) link,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final untitled = {
      for (final link in links)
        if (link.documentTitle == null) link.documentId,
    };
    if (untitled.isEmpty) return CursorPage(items: links);
    final titles = await _titles(untitled);
    return CursorPage(
      items: [
        for (final link in links)
          link.documentTitle != null
              ? link
              : _withTitle(link, titles[link.documentId]),
      ],
    );
  }

  /// The titles of [ids] the user may see.
  Future<Map<int, String>> _titles(Set<int> ids) async {
    try {
      final rows = await _client.getAllPages(
        '/api/documents/',
        parseItem: (json) => json is Map && json['id'] is int
            ? (json['id'] as int, '${json['title'] ?? ''}')
            : null,
        query: {'id__in': ids.join(','), 'fields': 'id,title'},
        quiet: true,
      );
      return {for (final (id, title) in rows) id: title};
    } on InstanceError {
      return const {};
    }
  }

  /// `GET /api/documents/<id>/share_links/`: only links that still work;
  /// needs the change permission on the Document.
  @override
  Future<List<ShareLink>> fetchShareLinks(int documentId) async {
    final json = await _client.getJson(
      '/api/documents/$documentId/share_links/',
    );
    final now = _now();
    return [
      if (json is List)
        for (final item in json)
          ?parsePaperlessNgxShareLink(
            item,
            baseUrl: _client.url.uri,
            now: now,
            documentId: documentId,
          ),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// `POST /api/share_links/`: the expiry becomes a point in time
  /// [expiresInDays] days from now, null until revoked.
  @override
  Future<ShareLink> createShareLink(
    int documentId, {
    int? expiresInDays,
    ShareLinkFileVersion fileVersion = ShareLinkFileVersion.archive,
  }) async {
    final now = _now();
    final link = parsePaperlessNgxShareLink(
      await _client.postJson('/api/share_links/', {
        'document': documentId,
        'expiration': expiresInDays == null
            ? null
            : now.toUtc().add(Duration(days: expiresInDays)).toIso8601String(),
        'file_version': fileVersion.name,
      }),
      baseUrl: _client.url.uri,
      now: now,
      documentId: documentId,
    );
    if (link == null) throw const NotPaperlessAiError();
    return link;
  }

  /// `DELETE /api/share_links/<id>/`.
  @override
  Future<void> revokeShareLink(int id) =>
      _client.delete('/api/share_links/$id/');
}

ShareLink _withTitle(ShareLink link, String? title) => ShareLink(
  id: link.id,
  documentId: link.documentId,
  url: link.url,
  createdAt: link.createdAt,
  expiresAt: link.expiresAt,
  expired: link.expired,
  fileVersion: link.fileVersion,
  documentTitle: title,
);

/// One Share Link of Paperless-ngx; null without id, slug, creation time or
/// Document. The per-Document list leaves out `document`: pass
/// [documentId] there. It is expired when `expiration` is before [now].
ShareLink? parsePaperlessNgxShareLink(
  Object? json, {
  required Uri baseUrl,
  required DateTime now,
  int? documentId,
}) {
  if (json is! Map) return null;
  final id = json['id'];
  final slug = json['slug'];
  final created = json['created'];
  final createdAt = created is String ? DateTime.tryParse(created) : null;
  final document = json['document'] is int
      ? json['document'] as int
      : documentId;
  if (id is! int || slug is! String || slug.isEmpty) return null;
  if (createdAt == null || document == null) return null;
  final expiration = json['expiration'];
  final expiresAt = expiration is String ? DateTime.tryParse(expiration) : null;
  final title = json['document_title'];
  return ShareLink(
    id: id,
    documentId: document,
    url: baseUrl
        .replace(path: '${baseUrl.path}/share/${Uri.encodeComponent(slug)}')
        .toString(),
    createdAt: createdAt,
    expiresAt: expiresAt,
    expired: expiresAt != null && expiresAt.isBefore(now),
    fileVersion: json['file_version'] == 'original'
        ? ShareLinkFileVersion.original
        : ShareLinkFileVersion.archive,
    documentTitle: title is String && title.isNotEmpty ? title : null,
  );
}
