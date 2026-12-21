part of '../fake_instance.dart';

/// Turning, removing and reordering the pages of a Document (Built-in
/// Archive, 4.8.2+): each edit is a new version; the one before stays and
/// can be made current again.
mixin _Pages on _FakeInstanceBase, _Documents {
  /// The current version per Document id (`current_version`); 1 when
  /// absent.
  Map<int, int> currentVersions = {};

  /// The bodies of `POST /api/documents/<id>/pages`, in order.
  final List<Object?> pageEditRequests = [];

  /// `(document, version)` of each
  /// `POST /api/documents/<id>/versions/<version>/activate`, in order.
  final List<(int, int)> activatedVersions = [];

  /// When set, `POST /api/documents/<id>/pages` answers 400 with this
  /// `code` and `error`, as for an encrypted PDF (`invalid_pdf`).
  ({String code, String error})? pageEditRefusal;

  /// The newest version of each Document id.
  final Map<int, int> _newestVersions = {};

  int _currentVersionOf(int id) => currentVersions[id] ?? 1;
}

final _pageRoutes = [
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
