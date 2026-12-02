/// Which file of a Document a Share Link hands out.
enum ShareLinkFileVersion {
  /// The archived PDF (the Instance's default).
  archive,

  /// The file as it was uploaded.
  original;

  static ShareLinkFileVersion parse(Object? value) =>
      value == 'original' ? original : archive;
}

/// A secret, public URL (`/share/<slug>`) through which people without an
/// account may open one Document of the Built-in Archive, as
/// `GET /api/documents/<id>/share-links` lists it (`ShareLinkInfo`).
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
    this.downloads = 0,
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

  /// How often the file was downloaded through the link.
  final int downloads;

  /// When the link was last opened; null when never.
  final DateTime? lastAccessAt;

  /// Title of the shared Document, populated by `GET /api/share-links`
  /// (`ShareLinkListItem`); null in per-Document responses.
  final String? documentTitle;

  /// Library of the shared Document, populated by `GET /api/share-links`
  /// (`ShareLinkListItem`); null in per-Document responses.
  final int? libraryId;

  /// Parses one `ShareLinkInfo`; null when it lacks an id, a Document, a
  /// creation time or an `http(s)` URL.
  static ShareLink? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final documentId = json['documentId'];
    final createdAt = _time(json['createdAt']);
    final url = json['url'];
    if (id is! int || documentId is! int || createdAt == null) return null;
    if (url is! String) return null;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return null;
    }
    final createdBy = json['createdBy'];
    final downloads = json['downloads'];
    final documentTitle = json['documentTitle'];
    final libraryId = json['libraryId'];
    return ShareLink(
      id: id,
      documentId: documentId,
      url: url,
      createdAt: createdAt,
      createdBy: createdBy is String && createdBy.isNotEmpty ? createdBy : null,
      expiresAt: _time(json['expiresAt']),
      expired: json['expired'] == true,
      fileVersion: ShareLinkFileVersion.parse(json['fileVersion']),
      downloads: downloads is int && downloads > 0 ? downloads : 0,
      lastAccessAt: _time(json['lastAccessAt']),
      documentTitle: documentTitle is String && documentTitle.isNotEmpty
          ? documentTitle
          : null,
      libraryId: libraryId is int ? libraryId : null,
    );
  }

  /// An epoch-milliseconds timestamp as UTC; null when absent.
  static DateTime? _time(Object? value) => value is num
      ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
      : null;
}
