/// Which file of a Document a Share Link hands out.
enum ShareLinkFileVersion {
  /// The archived PDF (the Instance's default).
  archive,

  /// The file as it was uploaded.
  original,
}

/// A secret, public URL (`/share/<slug>`) through which people without an
/// account may open one Document: of the Built-in Archive, as
/// `GET /api/documents/<id>/share-links` lists it (`ShareLinkInfo`), or of a
/// Paperless-ngx Instance.
class ShareLink {
  const ShareLink({
    required this.id,
    required this.documentId,
    required this.url,
    required this.createdAt,
    this.createdBy,
    this.expiresAt,
    this.expired = false,
    this.fileVersion = ShareLinkFileVersion.archive,
    this.downloads,
    this.lastAccessAt,
    this.documentTitle,
    this.libraryId,
  });

  final int id;
  final int documentId;

  /// The public URL, always `http` or `https`.
  final String url;
  final DateTime createdAt;

  /// The username of whoever created the link; null when unknown.
  final String? createdBy;

  /// When the link stops working; null when it works until revoked.
  final DateTime? expiresAt;

  /// The link no longer works because [expiresAt] has passed.
  final bool expired;
  final ShareLinkFileVersion fileVersion;

  /// How often the file was downloaded through the link; null when the
  /// Instance does not count it (Paperless-ngx).
  final int? downloads;

  /// When the link was last opened; null when never.
  final DateTime? lastAccessAt;

  /// Title of the shared Document, populated by `GET /api/share-links`
  /// (`ShareLinkListItem`); null in per-Document responses.
  final String? documentTitle;

  /// Library of the shared Document, populated by `GET /api/share-links`
  /// (`ShareLinkListItem`); null in per-Document responses.
  final int? libraryId;
}
