part of '../fake_instance.dart';

/// A tag, correspondent or document type of a [FakeInstance], listed by
/// `GET /api/metadata`.
class FakeMetadataItem {
  const FakeMetadataItem(
    this.id,
    this.name, {
    this.documentCount = 0,
    this.libraryId,
    this.color,
  });

  final int id;
  final String name;
  final int documentCount;

  /// Sent in the Built-in Archive only.
  final int? libraryId;

  /// Tags only, for example `#a6cee3`.
  final String? color;
}

/// A Custom Field definition of a [FakeInstance], listed by
/// `GET /api/metadata` with the `extra_data` the Instance sends.
class FakeCustomField {
  const FakeCustomField(
    this.id,
    this.name,
    this.dataType, {
    this.defaultCurrency,
    this.selectOptions = const [],
    this.libraryId,
  });

  final int id;
  final String name;
  final String dataType;
  final String? defaultCurrency;

  /// `{id, label}` maps, or plain strings as older Paperless-ngx sends.
  final List<Object> selectOptions;

  /// Sent in the Built-in Archive only.
  final int? libraryId;
}

/// Tags, correspondents, document types and Custom Fields.
mixin _Metadata on _FakeInstanceBase {
  /// Tags `GET /api/metadata` lists.
  List<FakeMetadataItem> tags = const [
    FakeMetadataItem(5, 'Invoice', color: '#a6cee3'),
    FakeMetadataItem(7, 'Tax', color: '#1f78b4'),
  ];

  /// Correspondents `GET /api/metadata` lists.
  List<FakeMetadataItem> correspondents = const [
    FakeMetadataItem(3, 'ACME Corp'),
  ];

  /// Document types `GET /api/metadata` lists.
  List<FakeMetadataItem> documentTypes = const [FakeMetadataItem(1, 'Bill')];

  /// Storage paths `GET /api/storage-paths` lists (Built-in Archive);
  /// one without a Library belongs to Library 1.
  List<FakeMetadataItem> storagePaths = const [];

  /// Custom Field definitions `GET /api/metadata` lists.
  List<FakeCustomField> customFields = const [];

  /// Whether `archive.capabilities.manageMetadata` is true.
  bool manageMetadata = true;

  int _nextMetadataId = 100;

  List<FakeMetadataItem> _metadataList(String kind) => switch (kind) {
    'tags' => tags,
    'correspondents' => correspondents,
    'document-types' => documentTypes,
    _ => const [],
  };

  void _setMetadataList(String kind, List<FakeMetadataItem> items) {
    switch (kind) {
      case 'tags':
        tags = items;
      case 'correspondents':
        correspondents = items;
      case 'document-types':
        documentTypes = items;
    }
  }

  /// The id of the [kind] item called [name], created when missing, as the
  /// Instance does for names in an edit.
  int _resolve(String kind, String name) {
    final items = _metadataList(kind);
    final found = items.where((i) => i.name == name).firstOrNull;
    if (found != null) return found.id;
    final id = items.fold(0, (max, i) => i.id > max ? i.id : max) + 1;
    _setMetadataList(kind, [...items, FakeMetadataItem(id, name)]);
    return id;
  }

  /// The new value of a correspondent or document type field of an edit
  /// [body]: kept when absent, cleared by null, else the named item.
  Object? _resolveField(Map<Object?, Object?> body, String field, String kind) {
    if (!body.containsKey(field)) return FakeDocument.keep;
    final name = body[field];
    return name is String && name.trim().isNotEmpty
        ? _resolve(kind, name)
        : null;
  }

  Map<String, Object?> _metadataJson(String kind, FakeMetadataItem i) {
    final builtin = archiveMode == FakeArchiveMode.builtin;
    return {
      'id': i.id,
      'name': i.name,
      if (kind == 'tags') 'color': i.color,
      'document_count': i.documentCount,
      if (builtin) 'library_id': i.libraryId,
    };
  }

  ResponseBody _listMetadataKind(String kind, Map<String, String> query) {
    final libFilter = int.tryParse(query['library'] ?? '');
    final items =
        _metadataList(kind)
            .where((i) => libFilter == null || i.libraryId == libFilter)
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return _json(200, [for (final i in items) _metadataJson(kind, i)]);
  }

  ResponseBody _createMetadataKind(String kind, RequestOptions options) {
    final body = options.data;
    if (body is! Map) return _json(400, {'error': 'Invalid request body'});
    final rawName = body['name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      return _json(400, {'error': 'Name is required'});
    }
    final name = rawName.trim();
    final builtin =
        archiveMode == FakeArchiveMode.builtin && builtinHasLibraries;
    final rawLib = body['libraryId'];
    final libraryId = builtin
        ? (rawLib is int
              ? rawLib
              : (libraries.isNotEmpty ? libraries.first.id : null))
        : null;
    if (builtin && !_canEditMetadataLibrary(options, libraryId)) {
      return _json(404, {'error': 'Library not found'});
    }
    final current = _metadataList(kind);
    final duplicate = current.any(
      (i) =>
          i.name.toLowerCase() == name.toLowerCase() &&
          i.libraryId == libraryId,
    );
    if (duplicate) {
      return _json(400, {'error': '"$name" exists already'});
    }
    final rawColor = body['color'];
    final created = FakeMetadataItem(
      _nextMetadataId++,
      name,
      libraryId: libraryId,
      color: kind == 'tags' && rawColor is String ? rawColor : null,
    );
    _setMetadataList(kind, [...current, created]);
    return _json(200, _metadataJson(kind, created));
  }

  ResponseBody _updateMetadataKind(
    String kind,
    int id,
    RequestOptions options,
  ) {
    final body = options.data;
    if (body is! Map) return _json(400, {'error': 'Invalid request body'});
    final current = _metadataList(kind);
    final index = current.indexWhere((i) => i.id == id);
    if (index == -1) return _json(404, {'error': 'Not found'});
    final existing = current[index];
    if (!_canEditMetadataLibrary(options, existing.libraryId)) {
      return _json(404, {'error': 'Not found'});
    }
    final rawName = body['name'];
    final nextName = rawName is String ? rawName.trim() : existing.name;
    if (nextName.isEmpty) {
      return _json(400, {'error': 'Name cannot be empty'});
    }
    final duplicate = current.any(
      (i) =>
          i.id != id &&
          i.name.toLowerCase() == nextName.toLowerCase() &&
          i.libraryId == existing.libraryId,
    );
    if (duplicate) {
      return _json(400, {'error': '"$nextName" exists already'});
    }
    final hasColor = kind == 'tags' && body.containsKey('color');
    final nextColor = hasColor
        ? (body['color'] is String ? body['color'] as String : null)
        : existing.color;
    final updated = FakeMetadataItem(
      existing.id,
      nextName,
      documentCount: existing.documentCount,
      libraryId: existing.libraryId,
      color: nextColor,
    );
    final next = List<FakeMetadataItem>.of(current)..[index] = updated;
    _setMetadataList(kind, next);
    return _json(200, {'ok': true});
  }

  ResponseBody _deleteMetadataKind(
    String kind,
    int id,
    RequestOptions options,
  ) {
    final current = _metadataList(kind);
    final existing = current.where((i) => i.id == id).firstOrNull;
    if (existing == null) return _json(404, {'error': 'Not found'});
    if (!_canEditMetadataLibrary(options, existing.libraryId)) {
      return _json(404, {'error': 'Not found'});
    }
    _setMetadataList(kind, [
      for (final i in current)
        if (i.id != id) i,
    ]);
    return _json(200, {'ok': true});
  }
}

final _metadataRoutes = [
  _Route('GET', r'/api/storage-paths', 'read', (fake, options, _) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(400, {'error': 'Storage paths are set in Paperless-ngx'});
    }
    return _json(200, [
      for (final p in fake.storagePaths)
        {
          'id': p.id,
          'libraryId': p.libraryId ?? 1,
          'name': p.name,
          'template': '{{ correspondent }}/{{ title }}',
          'documentCount': p.documentCount,
        },
    ]);
  }),
  _Route('GET', r'/api/metadata', 'read', (fake, options, _) {
    final builtin = fake.archiveMode == FakeArchiveMode.builtin;
    Map<String, Object?> item(FakeMetadataItem i) => {
      'id': i.id,
      'name': i.name,
      'color': ?i.color,
      'document_count': i.documentCount,
      if (builtin && i.libraryId != null) 'library_id': i.libraryId,
    };
    return _json(200, {
      'tags': [for (final i in fake.tags) item(i)],
      'correspondents': [for (final i in fake.correspondents) item(i)],
      'documentTypes': [for (final i in fake.documentTypes) item(i)],
      'customFields': [
        for (final f in fake.customFields)
          {
            'id': f.id,
            'name': f.name,
            'data_type': f.dataType,
            'extra_data': {
              'default_currency': f.defaultCurrency,
              'select_options': f.selectOptions,
            },
            if (builtin && f.libraryId != null) 'library_id': f.libraryId,
          },
      ],
    });
  }),
  _Route('GET', r'/api/(tags|correspondents|document-types)', 'read', (
    fake,
    options,
    m,
  ) {
    return fake._listMetadataKind(m.group(1)!, options.uri.queryParameters);
  }),
  _Route('POST', r'/api/(tags|correspondents|document-types)', 'metadata', (
    fake,
    options,
    m,
  ) {
    return fake._createMetadataKind(m.group(1)!, options);
  }),
  _Route(
    'PATCH',
    r'/api/(tags|correspondents|document-types)/(\d+)',
    'metadata',
    (fake, options, m) {
      return fake._updateMetadataKind(
        m.group(1)!,
        int.parse(m.group(2)!),
        options,
      );
    },
  ),
  _Route(
    'DELETE',
    r'/api/(tags|correspondents|document-types)/(\d+)',
    'metadata',
    (fake, options, m) {
      return fake._deleteMetadataKind(
        m.group(1)!,
        int.parse(m.group(2)!),
        options,
      );
    },
  ),
];
