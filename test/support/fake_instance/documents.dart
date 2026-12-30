part of '../fake_instance.dart';

/// The Document list, its facets, the detail, and deleting.
mixin _Documents on _FakeInstanceBase {
  /// The Documents `GET /api/documents` lists, in this order, cursor-paged.
  List<FakeDocument> documents = const [
    FakeDocument(42, title: 'Invoice ACME 2026-10'),
  ];

  /// When true, `GET /api/documents/facets` marks counts as approximate
  /// (Companion Mode on large archives).
  bool facetsApproximate = false;

  /// When false, Document pages come without their total `count`.
  bool pagesHaveCount = true;

  /// Sets the Processing Status of Document [id] (null is pending).
  void setStatus(int id, String? status) {
    documents = [
      for (final d in documents) d.id == id ? d.withStatus(status) : d,
    ];
  }

  FakeDocument? _document(int id) {
    for (final document in documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  /// Puts [document] in place of the Document with its id.
  void _replace(FakeDocument document) => documents = [
    for (final d in documents) d.id == document.id ? document : d,
  ];

  /// The query parameters that pick and order the Documents. A Built-in
  /// cursor only fits the query it came from.
  static const _listParams = {
    'q', 'query', 'sort', 'tags', 'tagsAll', 'tagsNone', 'correspondent', //
    'documentType',
    'storagePath',
    'library',
    'createdFrom',
    'createdTo',
    'addedFrom',
    'addedTo',
    'modifiedFrom',
    'cf',
  };

  /// `GET /api/documents` with filters, sort and cursor paging. Built-in
  /// cursors are `fc<offset>~<query>` and are rejected for another query;
  /// Companion cursors are `p<page>` like Paperless-ngx, where an unknown
  /// cursor silently means page 1.
  ResponseBody _listDocuments(Map<String, String> query) {
    final limit = (int.tryParse(query['limit'] ?? '') ?? 25).clamp(1, 250);
    final matching = _filtered(query);
    final companion = archiveMode == FakeArchiveMode.paperless;
    final cursor = query['cursor'];

    final int start;
    if (companion) {
      final page = RegExp(r'^p(\d+)$').firstMatch(cursor ?? '')?.group(1);
      start = ((int.tryParse(page ?? '') ?? 1) - 1) * limit;
    } else {
      final parsed = _parseBuiltinCursor(cursor, query);
      if (parsed == null || parsed > matching.length) {
        return _json(400, {
          'error': 'Invalid cursor',
          'code': 'invalid_cursor',
        });
      }
      start = parsed;
    }
    final end = (start + limit).clamp(0, matching.length);
    final page = start >= matching.length
        ? const <FakeDocument>[]
        : matching.sublist(start, end);
    final String? next;
    if (end >= matching.length) {
      next = null;
    } else if (companion) {
      next = 'p${start ~/ limit + 2}';
    } else {
      next = 'fc$end~${_querySignature(query)}';
    }
    return _json(200, {
      'count': query['count'] == 'false' || !pagesHaveCount
          ? null
          : matching.length,
      'results': [
        for (final document in page)
          _row(document, searched: (query['q'] ?? query['query'] ?? '') != ''),
      ],
      'nextCursor': next,
    });
  }

  /// `GET /api/documents/facets`: per-id counts over the Documents the
  /// filters match. Ids without Documents are left out, like the server.
  ResponseBody _facets(Map<String, String> query) {
    final matching = _filtered(query);
    List<Map<String, int>> counts(Iterable<int?> ids) {
      final byId = <int, int>{};
      for (final id in ids) {
        if (id != null) byId[id] = (byId[id] ?? 0) + 1;
      }
      return [
        for (final e in byId.entries) {'id': e.key, 'count': e.value},
      ];
    }

    return _json(200, {
      'tags': counts(matching.expand((d) => d.tags)),
      'correspondents': counts(matching.map((d) => d.correspondent)),
      'documentTypes': counts(matching.map((d) => d.documentType)),
      'total': matching.length,
      if (facetsApproximate) 'approximate': true,
    });
  }

  static int? _parseBuiltinCursor(String? cursor, Map<String, String> query) {
    if (cursor == null) return 0;
    final match = RegExp(r'^fc(\d+)(?:~(.*))?$').firstMatch(cursor);
    if (match == null) return null;
    final signature = match.group(2);
    if (signature != null && signature != _querySignature(query)) return null;
    return int.parse(match.group(1)!);
  }

  static String _querySignature(Map<String, String> query) {
    final keys = query.keys.where(_listParams.contains).toList()..sort();
    return base64Url.encode(
      utf8.encode([for (final k in keys) '$k=${query[k]}'].join('&')),
    );
  }

  List<FakeDocument> _filtered(Map<String, String> query) {
    List<int> ids(String key) => [
      for (final part in (query[key] ?? '').split(','))
        ?int.tryParse(part.trim()),
    ];
    final text = (query['q'] ?? query['query'] ?? '').toLowerCase();
    final tagsAny = ids('tags');
    final tagsAll = ids('tagsAll');
    final tagsNone = ids('tagsNone');
    final correspondents = ids('correspondent');
    final types = ids('documentType');
    final storagePath = query['storagePath'];
    final libraries = ids('library');
    final indexed = [
      for (final (i, d) in documents.indexed)
        if ((text.isEmpty || d.title.toLowerCase().contains(text)) &&
            (tagsAny.isEmpty || d.tags.any(tagsAny.contains)) &&
            tagsAll.every(d.tags.contains) &&
            !d.tags.any(tagsNone.contains) &&
            (query['correspondent'] != 'none' || d.correspondent == null) &&
            (correspondents.isEmpty ||
                correspondents.contains(d.correspondent)) &&
            (query['documentType'] != 'none' || d.documentType == null) &&
            (types.isEmpty || types.contains(d.documentType)) &&
            (storagePath == null ||
                (storagePath == 'none'
                    ? d.storagePath == null
                    : '${d.storagePath}' == storagePath)) &&
            (libraries.isEmpty || libraries.contains(_libraryOf(d))) &&
            _inRange(d.created, query['createdFrom'], query['createdTo']) &&
            _inRange(d.added, query['addedFrom'], query['addedTo']) &&
            // Rows report `added` as their `modified`, too.
            _inRange(d.added, query['modifiedFrom'], null))
          (i, d),
    ];
    final sort = query['sort'] ?? (text.isEmpty ? '-created' : 'relevance');
    final descending = sort.startsWith('-');
    final field = descending ? sort.substring(1) : sort;
    int compare((int, FakeDocument) a, (int, FakeDocument) b) {
      final order = switch (field) {
        'created' => (a.$2.created ?? '').compareTo(b.$2.created ?? ''),
        'added' || 'modified' => (a.$2.added ?? '').compareTo(b.$2.added ?? ''),
        'title' => a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase()),
        _ => 0,
      };
      // Ties keep the order of [documents] (a stable sort).
      if (order == 0) return a.$1.compareTo(b.$1);
      return descending ? -order : order;
    }

    indexed.sort(compare);
    return [for (final (_, d) in indexed) d];
  }

  static bool _inRange(String? value, String? from, String? to) {
    if (from == null && to == null) return true;
    if (value == null) return false;
    final day = value.length >= 10 ? value.substring(0, 10) : value;
    if (from != null && day.compareTo(from) < 0) return false;
    if (to != null && day.compareTo(to) > 0) return false;
    return true;
  }

  /// A list row; the snippet comes only with a keyword search.
  Map<String, Object?> _row(FakeDocument d, {required bool searched}) => {
    'id': d.id,
    'title': d.title,
    'created': d.created,
    'correspondent': d.correspondent,
    'document_type': d.documentType,
    'tags': d.tags,
    'added': d.added,
    'modified': d.added,
    'original_file_name': d.originalFileName,
    'mime_type': d.mimeType,
    'page_count': d.pageCount,
    'archive_serial_number': null,
    'storage_path': d.storagePath,
    'owner': null,
    'library_id': _libraryOf(d),
    'custom_fields': [
      for (final MapEntry(:key, :value) in d.customFields.entries)
        {'field': key, 'value': value},
    ],
    'status': d.status,
    if (searched) 'snippet': ?d.snippet,
  };
}

final _documentRoutes = [
  _Route('GET', r'/api/documents', 'read', (fake, options, _) {
    return fake._listDocuments(options.uri.queryParameters);
  }),
  _Route('GET', r'/api/documents/facets', 'read', (fake, options, _) {
    return fake._facets(options.uri.queryParameters);
  }),
  _Route('GET', r'/api/documents/(\d+)', 'read', (fake, options, m) {
    final document = fake._document(int.parse(m.group(1)!));
    if (document == null) {
      return _json(404, {'error': 'Document not found'});
    }
    return _json(200, {
      ...fake._row(document, searched: false),
      'content': document.content,
      'has_archive': document.hasArchive,
      if (fake.archiveMode == FakeArchiveMode.builtin)
        'note_count': fake.noteRecords[document.id]?.length ?? 0,
      if (fake.archiveMode == FakeArchiveMode.builtin)
        'current_version': fake._currentVersionOf(document.id),
      'url': '/documents/${document.id}',
      'role': null,
    });
  }),
  _Route('DELETE', r'/api/documents/(-?\d+)', 'delete', (fake, options, m) {
    final id = int.parse(m.group(1)!);
    if (id <= 0) {
      return _json(400, {'error': 'Invalid document id'});
    }
    final document = fake._document(id);
    if (document == null) {
      return _json(404, {'error': 'Document not found'});
    }
    final denied = fake._denyUnlessWritable(options, document);
    if (denied != null) return denied;
    fake.documents = [
      for (final d in fake.documents)
        if (d.id != id) d,
    ];
    return ResponseBody.fromString('', 204);
  }),
];
