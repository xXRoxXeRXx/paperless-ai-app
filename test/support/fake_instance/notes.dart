part of '../fake_instance.dart';

/// The notes of Documents (Built-in Archive only).
mixin _Notes on _FakeInstanceBase, _Documents {
  /// The notes per Document id, newest first, as
  /// `GET /api/documents/<id>/notes` lists them.
  Map<int, List<Map<String, Object?>>> noteRecords = {};

  /// The bodies of `POST /api/documents/<id>/notes`, in order.
  final List<Object?> noteRequests = [];

  /// The clock behind `createdAt` of new notes.
  DateTime noteNow = DateTime.utc(2026, 12, 1, 9);

  int _nextNoteId = 1;
}

final _noteRoutes = [
  _Route('GET', r'/api/documents/(\d+)/notes', 'read', (fake, options, m) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
    }
    final id = int.parse(m.group(1)!);
    if (fake._document(id) == null) {
      return _json(404, {'error': 'Document not found'});
    }
    return _json(200, fake.noteRecords[id] ?? const <Map<String, Object?>>[]);
  }),
  _Route('POST', r'/api/documents/(\d+)/notes', 'write', (fake, options, m) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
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
    fake.noteRequests.add(body);
    if (body is! Map) return _json(400, {'error': 'Invalid body'});
    final rawText = body['text'];
    final text = rawText is String ? rawText.trim() : '';
    if (text.isEmpty) {
      return _json(400, {
        'error': 'Note cannot be empty',
        'code': 'empty_note',
      });
    }
    final key = fake.keys[_presentedKey(options)];
    final author = key?.displayName ?? key?.username ?? 'anna';
    final note = <String, Object?>{
      'id': fake._nextNoteId++,
      'text': text,
      'createdAt': fake.noteNow.millisecondsSinceEpoch,
      if (key != null && !key.legacy)
        'user': {
          'id': 1,
          'username': key.username,
          if (key.displayName != null) 'displayName': key.displayName,
        },
      'author': author,
      'canDelete': true,
    };
    final updated = [note, ...?fake.noteRecords[id]];
    fake.noteRecords[id] = updated;
    return _json(201, updated);
  }),
  _Route('DELETE', r'/api/documents/(\d+)/notes/(\d+)', 'write', (
    fake,
    options,
    m,
  ) {
    if (fake.archiveMode != FakeArchiveMode.builtin) {
      return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
    }
    final docId = int.parse(m.group(1)!);
    final noteId = int.parse(m.group(2)!);
    if (fake._document(docId) == null) {
      return _json(404, {'error': 'Document not found'});
    }
    final notes = fake.noteRecords[docId] ?? const <Map<String, Object?>>[];
    final existing = notes.where((n) => n['id'] == noteId).firstOrNull;
    if (existing == null) {
      return _json(404, {'error': 'Note not found'});
    }
    if (existing['canDelete'] != true) {
      return _json(403, {'error': 'Forbidden'});
    }
    fake.noteRecords[docId] = [
      for (final n in notes)
        if (n['id'] != noteId) n,
    ];
    return _json(200, {'ok': true});
  }),
];
