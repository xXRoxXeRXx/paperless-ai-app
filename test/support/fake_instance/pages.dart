part of '../fake_instance.dart';

/// Turning, removing and reordering the pages of a Document (Built-in
/// Archive, 4.8.2+): each edit is a new version; the one before stays and
/// can be made current again.
mixin _Pages on _FakeInstanceBase, _Documents {
  /// The current version per Document id (`current_version`); 1 when
  /// absent.
  Map<int, int> currentVersions = {};

  /// The file per Document id that `GET /api/documents/<id>/file` answers
  /// instead of [FakeInstance.fileBytes].
  final Map<int, Uint8List> files = {};

  /// The original per Document id that `/file?original=true` answers.
  final Map<int, Uint8List> originals = {};

  /// Each file `POST /api/documents/<id>/versions` stored, in order.
  final List<({int document, String fileName, int length})> versionUploads = [];

  /// When true, `POST /api/documents/<id>/versions` rejects the file.
  bool rejectVersions = false;

  /// The bodies of `POST /api/documents/<id>/pages`, in order.
  final List<Object?> pageEditRequests = [];

  /// `(document, version)` of each
  /// `POST /api/documents/<id>/versions/<version>/activate`, in order.
  final List<(int, int)> activatedVersions = [];

  /// When set, `POST /api/documents/<id>/pages` answers 400 with this
  /// `code` and `error`, as for an encrypted PDF (`invalid_pdf`).
  ({String code, String error})? pageEditRefusal;

  /// The bodies of `POST /api/documents/<id>/split`, in order.
  final List<Object?> splitRequests = [];

  /// The bodies of `POST /api/documents/merge`, in order.
  final List<Object?> mergeRequests = [];

  /// The newest version of each Document id.
  final Map<int, int> _newestVersions = {};

  int _currentVersionOf(int id) => currentVersions[id] ?? 1;
}

final _pageRoutes = [
  _Route('POST', r'/api/documents/(\d+)/versions', 'write', (fake, options, m) {
    final id = int.parse(m.group(1)!);
    final form = options.data;
    if (form is! FormData || form.files.isEmpty) {
      return _json(400, {'error': 'Send the files as multipart/form-data'});
    }
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {'code': 'not_supported_by_backend'});
    }
    final file = form.files.first.value;
    if (fake.rejectVersions) {
      return _json(200, {
        'results': [
          {'status': 'rejected', 'error': 'Unsupported file type'},
        ],
      });
    }
    fake.versionUploads.add((
      document: id,
      fileName: file.filename ?? '',
      length: file.length,
    ));
    final version =
        (fake._newestVersions[id] ?? fake._currentVersionOf(id)) + 1;
    fake._newestVersions[id] = version;
    fake.currentVersions[id] = version;
    return _json(200, {
      'results': [
        {'status': 'stored', 'documentId': id},
      ],
    });
  }),
  _Route('POST', r'/api/documents/(\d+)/pages', 'write', (fake, options, m) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {
        'error': 'Editing PDFs is not supported by this backend',
        'code': 'not_supported_by_backend',
      });
    }
    final id = int.parse(m.group(1)!);
    final document = fake._document(id);
    if (document == null) {
      return _json(404, {'error': 'Document not found'});
    }
    if (!fake._canEditMetadataLibrary(options, fake._libraryOf(document))) {
      return _json(403, {'error': 'Forbidden'});
    }
    final body = options.data;
    fake.pageEditRequests.add(body);
    if (fake.pageEditRefusal case (:final code, :final error)) {
      return _json(400, {'error': error, 'code': code});
    }
    if (body is! Map || body['pages'] is! List) {
      return _json(400, {'error': 'Invalid body'});
    }
    final pages = body['pages'] as List;
    final version =
        (fake._newestVersions[id] ?? fake._currentVersionOf(id)) + 1;
    fake._newestVersions[id] = version;
    fake.currentVersions[id] = version;
    return _json(200, {
      'ok': true,
      'version': version,
      'pages': pages.length,
      'comment': 'Pages edited',
    });
  }),
  _Route('POST', r'/api/documents/(\d+)/split', 'write', (fake, options, m) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {
        'error': 'Editing PDFs is not supported by this backend',
        'code': 'not_supported_by_backend',
      });
    }
    final id = int.parse(m.group(1)!);
    final document = fake._document(id);
    if (document == null) {
      return _json(404, {'error': 'Document not found'});
    }
    final body = options.data;
    fake.splitRequests.add(body);
    if (body is! Map || body['parts'] is! List) {
      return _json(400, {'error': 'Invalid body'});
    }
    final parts = body['parts'] as List;
    if (parts.length < 2) {
      return _json(400, {
        'error': 'Split into at least two parts',
        'code': 'invalid_split',
      });
    }
    final deleteOriginal = body['deleteOriginal'] == true;
    final key = fake.keys[_presentedKey(options)];
    if (deleteOriginal && !(key?.scopes.contains('delete') ?? false)) {
      return _json(403, {
        'error': 'The API key does not have the "delete" scope',
      });
    }
    if (deleteOriginal) {
      fake.trashedDocuments = [
        for (final d in fake.documents)
          if (d.id == id)
            FakeTrashedDocument(
              d,
              deletedAt: DateTime.utc(2026, 12).millisecondsSinceEpoch,
            ),
        ...fake.trashedDocuments,
      ];
    }
    var next = fake.documents.fold(0, (max, d) => d.id > max ? d.id : max);
    final created = [
      for (final (i, part) in parts.indexed)
        FakeDocument(
          ++next,
          title: '${document.title} (${i + 1}/${parts.length})',
          pageCount: (part as List).length,
          libraryId: document.libraryId,
        ),
    ];
    fake.documents = [
      ...created,
      for (final d in fake.documents)
        if (!deleteOriginal || d.id != id) d,
    ];
    return _json(200, {
      'documents': [for (final d in created) d.id],
    });
  }),
  _Route('POST', r'/api/documents/merge', 'write', (fake, options, m) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {
        'error': 'Editing PDFs is not supported by this backend',
        'code': 'not_supported_by_backend',
      });
    }
    final body = options.data;
    fake.mergeRequests.add(body);
    if (body is! Map || body['ids'] is! List) {
      return _json(400, {'error': 'Invalid body'});
    }
    final ids = [for (final id in body['ids'] as List) id as int];
    if (ids.length < 2) {
      return _json(400, {'error': 'Merge at least two documents'});
    }
    final docs = [for (final id in ids) ?fake._document(id)];
    if (docs.length != ids.length) {
      return _json(404, {'error': 'Document not found'});
    }
    final library = fake._libraryOf(docs.first);
    if (docs.any((d) => fake._libraryOf(d) != library)) {
      return _json(400, {'error': 'All documents must be in the same library'});
    }
    if (!fake._canEditMetadataLibrary(options, library)) {
      return _json(403, {'error': 'Forbidden'});
    }
    final deleteOriginals = body['deleteOriginals'] == true;
    final key = fake.keys[_presentedKey(options)];
    if (deleteOriginals && !(key?.scopes.contains('delete') ?? false)) {
      return _json(403, {
        'error': 'The API key does not have the "delete" scope',
      });
    }
    if (deleteOriginals) {
      fake.trashedDocuments = [
        for (final d in fake.documents)
          if (ids.contains(d.id))
            FakeTrashedDocument(
              d,
              deletedAt: DateTime.utc(2026, 12).millisecondsSinceEpoch,
            ),
        ...fake.trashedDocuments,
      ];
    }
    final next =
        fake.documents.fold(0, (max, d) => d.id > max ? d.id : max) + 1;
    final title = body['title'];
    final merged = FakeDocument(
      next,
      title: title is String && title.isNotEmpty ? title : docs.first.title,
      pageCount: docs.fold<int>(0, (sum, d) => sum + (d.pageCount ?? 1)),
      libraryId: docs.first.libraryId,
    );
    fake.documents = [
      merged,
      for (final d in fake.documents)
        if (!deleteOriginals || !ids.contains(d.id)) d,
    ];
    return _json(200, {'documentId': next});
  }),
  _Route('POST', r'/api/documents/(\d+)/versions/(\d+)/activate', 'write', (
    fake,
    options,
    m,
  ) {
    final id = int.parse(m.group(1)!);
    if (fake._document(id) == null) {
      return _json(404, {'error': 'Document not found'});
    }
    final version = int.parse(m.group(2)!);
    fake.activatedVersions.add((id, version));
    fake.currentVersions[id] = version;
    return _json(200, {'ok': true});
  }),
];
