part of '../fake_instance.dart';

/// One trashed Document of a [FakeInstance], listed by `GET /api/trash`.
class FakeTrashedDocument {
  const FakeTrashedDocument(
    this.document, {
    required this.deletedAt,
    this.deletedBy,
    this.purgeAt,
  });

  final FakeDocument document;

  /// Epoch milliseconds when the Document was moved to Trash.
  final int deletedAt;

  /// Username of who deleted it, or null.
  final String? deletedBy;

  /// Epoch milliseconds when the Instance will purge it automatically, or null.
  final int? purgeAt;
}

/// The Built-in Archive's Trash: listing, restoring and purging.
mixin _Trash on _FakeInstanceBase, _Documents {
  /// Documents currently in the Built-in Archive's Trash.
  List<FakeTrashedDocument> trashedDocuments = [];

  /// Document ids whose restore fails with an error message in bulk restore.
  Set<int> failRestoreIds = {};

  /// Document ids whose purge fails with an error message in `/api/trash/purge`.
  Set<int> failPurgeIds = {};

  /// `POST /api/documents/bulk` with `action: restore`.
  ResponseBody _bulkRestore(Map<Object?, Object?> body) {
    if (archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {
        'error': 'Restoring documents is not supported by this backend',
        'code': 'not_supported_by_backend',
      });
    }
    final rawIds = body['ids'];
    if (rawIds is! List || rawIds.isEmpty) {
      return _json(400, {'error': 'ids required'});
    }
    final ids = [
      for (final id in rawIds)
        if (id is int) id,
    ];
    var ok = 0;
    final failed = <Map<String, Object?>>[];
    for (final id in ids) {
      final trashed = trashedDocuments
          .where((t) => t.document.id == id)
          .firstOrNull;
      if (trashed == null) {
        failed.add({'id': id, 'error': 'Document not found'});
        continue;
      }
      if (failRestoreIds.contains(id)) {
        failed.add({'id': id, 'error': 'Not allowed to restore document'});
        continue;
      }
      trashedDocuments = [
        for (final t in trashedDocuments)
          if (t.document.id != id) t,
      ];
      documents = [trashed.document, ...documents];
      ok++;
    }
    return _json(200, {'ok': ok, 'failed': failed});
  }
}

ResponseBody _trashNotSupported() => _json(409, {
  'error': 'The trash is not supported by this backend',
  'code': 'not_supported_by_backend',
});

final _trashRoutes = [
  _Route('GET', r'/api/trash', 'read', (fake, options, _) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _trashNotSupported();
    }
    final limit =
        int.tryParse(options.uri.queryParameters['limit'] ?? '') ?? 100;
    final items = fake.trashedDocuments.take(limit).toList();
    return _json(200, [
      for (final t in items)
        {
          ...fake._row(t.document, searched: false),
          'deletedAt': t.deletedAt,
          'deletedBy': t.deletedBy,
          'purgeAt': t.purgeAt,
        },
    ]);
  }),
  _Route('POST', r'/api/trash/purge', 'delete', (fake, options, _) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _trashNotSupported();
    }
    final body = options.data;
    if (body is! Map || body['ids'] is! List || (body['ids'] as List).isEmpty) {
      return _json(400, {'error': 'ids required'});
    }
    final ids = [
      for (final id in body['ids'] as List)
        if (id is int) id,
    ];
    var purged = 0;
    final failed = <Map<String, Object?>>[];
    for (final id in ids) {
      final exists = fake.trashedDocuments.any((t) => t.document.id == id);
      if (!exists) {
        failed.add({'id': id, 'error': 'Document not found in trash'});
        continue;
      }
      if (fake.failPurgeIds.contains(id)) {
        failed.add({
          'id': id,
          'error': 'Only library owners can empty the trash',
        });
        continue;
      }
      fake.trashedDocuments = [
        for (final t in fake.trashedDocuments)
          if (t.document.id != id) t,
      ];
      purged++;
    }
    return _json(200, {'purged': purged, 'failed': failed});
  }),
];
