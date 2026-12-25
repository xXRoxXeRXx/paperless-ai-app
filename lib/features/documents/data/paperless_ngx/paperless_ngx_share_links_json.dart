import '../share_link.dart';

// How the Paperless-ngx API writes Share Links. Only the Paperless-ngx
// repository uses this; the model knows nothing of the wire format.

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
