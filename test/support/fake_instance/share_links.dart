part of '../fake_instance.dart';

/// Share Links of Documents (Built-in Archive only).
mixin _ShareLinks on _FakeInstanceBase, _Documents {
  /// `archive.shareLinks` (Paperless-AI 4.8.1+); null leaves it out, as
  /// 4.8.0 does. Creating a Share Link needs it true.
  bool? shareLinks;

  /// `archive.shareLinkList` (Paperless-AI 4.9.0+); null leaves it out, as
  /// 4.8.x does. Listing Share Links across all Documents needs it true.
  bool? shareLinkList;

  /// The Share Links of all Documents, as `ShareLinkInfo` JSON, newest
  /// first, as `GET /api/documents/<id>/share-links` lists them.
  List<Map<String, Object?>> shareLinkRecords = [];

  /// The bodies of `POST /api/documents/<id>/share-links`, in order.
  final List<Object?> shareLinkRequests = [];

  /// The clock behind `createdAt` and `expiresAt` of new Share Links.
  DateTime shareLinkNow = DateTime.utc(2026, 12, 1, 9);

  int _nextShareLinkId = 1;

  /// Null when the caller may manage the Share Links of Document [id]
  /// (Built-in Archive, write access to its Library); else the answer.
  ResponseBody? _shareLinkAccess(RequestOptions options, int id) {
    if (archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {'error': 'Share links need the built-in archive'});
    }
    final document = _document(id);
    if (document == null) return _json(404, {'error': 'Document not found'});
    if (!_canEditMetadataLibrary(options, _libraryOf(document))) {
      return _json(403, {'error': 'Forbidden'});
    }
    return null;
  }
}

final _shareLinkRoutes = [
  _Route('GET', r'/api/share-links', 'read', (fake, options, _) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {'error': 'Share links need the built-in archive'});
    }
    final query = options.uri.queryParameters;
    final expiredParam = query['expired'];
    final libraryFilter = int.tryParse(query['libraryId'] ?? '');
    final matching = <Map<String, Object?>>[];
    for (final link in fake.shareLinkRecords) {
      final docId = link['documentId'];
      if (docId is! int) continue;
      final doc = fake._document(docId);
      if (doc == null) continue;
      final libId = link['libraryId'] as int? ?? fake._libraryOf(doc);
      if (!fake._canEditMetadataLibrary(options, libId)) continue;
      if (expiredParam == 'true' && link['expired'] != true) continue;
      if (expiredParam == 'false' && link['expired'] == true) continue;
      if (libraryFilter != null && libId != libraryFilter) continue;
      matching.add({
        ...link,
        'documentTitle': link['documentTitle'] ?? doc.title,
        'libraryId': ?libId,
      });
    }
    final limit = (int.tryParse(query['limit'] ?? '') ?? 25).clamp(1, 250);
    final start = int.tryParse(query['cursor'] ?? '') ?? 0;
    final end = (start + limit).clamp(0, matching.length);
    final page = start >= matching.length
        ? const <Map<String, Object?>>[]
        : matching.sublist(start, end);
    return _json(200, {
      'count': matching.length,
      'results': page,
      'nextCursor': end < matching.length ? '$end' : null,
    });
  }),
  _Route('GET', r'/api/documents/(\d+)/share-links', 'read', (
    fake,
    options,
    m,
  ) {
    final denied = fake._shareLinkAccess(options, int.parse(m.group(1)!));
    if (denied != null) return denied;
    final id = int.parse(m.group(1)!);
    return _json(200, [
      for (final link in fake.shareLinkRecords)
        if (link['documentId'] == id) link,
    ]);
  }),
  _Route('POST', r'/api/documents/(\d+)/share-links', 'write', (
    fake,
    options,
    m,
  ) {
    final id = int.parse(m.group(1)!);
    final denied = fake._shareLinkAccess(options, id);
    if (denied != null) return denied;
    if (fake.shareLinks != true) {
      return _json(403, {
        'error': 'Share links are switched off',
        'code': 'share_links_off',
      });
    }
    final body = options.data;
    fake.shareLinkRequests.add(body);
    if (body is! Map) return _json(400, {'error': 'Invalid body'});
    final days = body['expiresInDays'];
    final at = body['expiresAt'];
    if ((days != null && at != null) ||
        (days != null && (days is! int || days < 1 || days > 3650))) {
      return _json(400, {'error': 'Invalid expiry', 'code': 'bad_expiry'});
    }
    final now = fake.shareLinkNow.millisecondsSinceEpoch;
    final linkId = fake._nextShareLinkId++;
    final link = <String, Object?>{
      'id': linkId,
      'documentId': id,
      'url': '${FakeInstance.baseUrl}/share/slug$linkId',
      'createdAt': now,
      'createdBy': fake.keys[_presentedKey(options)]?.username,
      'expiresAt': days is int ? now + days * 86400000 : at,
      'expired': false,
      'fileVersion': body['fileVersion'] ?? 'archive',
      'downloads': 0,
      'lastAccessAt': null,
    };
    fake.shareLinkRecords = [link, ...fake.shareLinkRecords];
    return _json(201, link);
  }),
  _Route('DELETE', r'/api/share-links/(\d+)', 'write', (fake, options, m) {
    final id = int.parse(m.group(1)!);
    final link = fake.shareLinkRecords.where((l) => l['id'] == id).firstOrNull;
    if (link == null) return _json(404, {'error': 'Share link not found'});
    final denied = fake._shareLinkAccess(options, link['documentId']! as int);
    if (denied != null) return denied;
    fake.shareLinkRecords = [
      for (final l in fake.shareLinkRecords)
        if (l['id'] != id) l,
    ];
    return _json(200, {'ok': true});
  }),
];
