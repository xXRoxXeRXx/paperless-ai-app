part of '../fake_instance.dart';

/// Changing the metadata of one Document or of many at once.
mixin _DocumentEdits on _FakeInstanceBase, _Metadata, _Documents {
  /// The bodies of `PATCH /api/documents/<id>`, in order.
  final List<Object?> documentEditRequests = [];

  /// The `edit` objects of `POST /api/documents/bulk` with `action: edit`,
  /// in order.
  final List<Object?> bulkEditRequests = [];

  /// Document ids whose change fails with an error message in a bulk edit.
  Set<int> failEditIds = {};

  /// Custom Field ids whose values a Document edit drops with a note, as
  /// a value the Instance cannot convert.
  Set<int> dropCustomFieldIds = {};

  /// The new storage path of [document] from an edit [body]: kept when
  /// absent, else the id or null. A String is the refusal: Companion
  /// Mode has no storage paths, and one must belong to the Document's
  /// Library.
  Object? _storagePathOf(Map<Object?, Object?> body, FakeDocument document) {
    if (!body.containsKey('storagePath')) return FakeDocument.keep;
    if (archiveMode != FakeArchiveMode.builtin) {
      return 'Storage paths are set in Paperless-ngx';
    }
    final id = body['storagePath'];
    if (id == null) return null;
    final path = storagePaths.where((p) => p.id == id).firstOrNull;
    if (path == null || (path.libraryId ?? 1) != _libraryOf(document)) {
      return 'Storage path not found in this library';
    }
    return id;
  }

  /// The Custom Field values of [document] with the `customFields` of an
  /// edit [body] merged in, as Paperless-AI does: each goes by name (in the
  /// Document's Library) as text, converted by the field's type. A name it
  /// does not know or a value it cannot convert is left out with a note.
  Map<int, Object?>? _customFieldsOf(
    Map<Object?, Object?> body,
    FakeDocument document,
    List<String> notes,
  ) {
    final edits = body['customFields'];
    if (edits is! List) return null;
    final library = _libraryOf(document);
    final merged = {...document.customFields};
    for (final edit in edits) {
      if (edit is! Map) continue;
      final name = edit['field_name'];
      final text = edit['value'];
      if (name is! String || text is! String) continue;
      final field = customFields
          .where(
            (f) =>
                f.name == name &&
                (library == null || (f.libraryId ?? 1) == library),
          )
          .firstOrNull;
      if (field == null) {
        notes.add('Custom field "$name" does not exist in Paperless');
        continue;
      }
      final value = dropCustomFieldIds.contains(field.id)
          ? null
          : _convertCustomField(field, text);
      if (value == null) {
        notes.add(
          'Value "$text" is not valid for custom field "$name" '
          '(${field.dataType})',
        );
        continue;
      }
      merged[field.id] = value;
    }
    return merged;
  }

  /// [text] converted for [field] as Paperless-AI converts it; null when
  /// it does not fit the type.
  static Object? _convertCustomField(FakeCustomField field, String text) {
    final v = text.trim();
    switch (field.dataType) {
      case 'string':
        return v.length > 128 ? v.substring(0, 128) : v;
      case 'longtext':
        return v;
      case 'url':
        return RegExp(
                  r'^[a-z][a-z0-9+.-]*://[^/\s]',
                  caseSensitive: false,
                ).hasMatch(v) &&
                !v.contains(RegExp(r'\s'))
            ? v
            : null;
      case 'date':
        return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) ? v : null;
      case 'boolean':
        return switch (v) {
          'true' => true,
          'false' => false,
          _ => null,
        };
      case 'integer':
        return num.tryParse(v)?.round();
      case 'float':
        return double.tryParse(v);
      case 'monetary':
        final match = RegExp(r'^([A-Z]{3})?(-?\d+(?:\.\d+)?)$').firstMatch(v);
        if (match == null) return null;
        final currency = match.group(1) ?? field.defaultCurrency ?? '';
        return '$currency${double.parse(match.group(2)!).toStringAsFixed(2)}';
      case 'select':
        for (final (index, option) in field.selectOptions.indexed) {
          if (option == v) return index;
          if (option is Map && option['label'] == v) return option['id'];
        }
        return null;
      default:
        return null;
    }
  }

  /// `PATCH /api/documents/<id>`: changes the metadata of one Document.
  ResponseBody _editDocument(RequestOptions options, int id) {
    final document = _document(id);
    if (document == null) return _json(404, {'error': 'Document not found'});
    final denied = _denyUnlessWritable(options, document);
    if (denied != null) return denied;
    final body = options.data;
    documentEditRequests.add(body);
    if (body is! Map) return _json(400, {'error': 'Invalid body'});
    final title = body['title'];
    final created = body['created'];
    final tags = body['tags'];
    final libraryId = body['libraryId'];
    final storagePath = _storagePathOf(body, document);
    if (storagePath is String) return _json(400, {'error': storagePath});
    final notes = <String>[];
    final updated = document.edited(
      title: title is String && title.trim().isNotEmpty ? title : null,
      created: created is String ? created : null,
      correspondent: _resolveField(body, 'correspondent', 'correspondents'),
      documentType: _resolveField(body, 'documentType', 'document-types'),
      storagePath: storagePath,
      tags: tags is List
          ? [
              for (final name in tags.whereType<String>())
                _resolve('tags', name),
            ]
          : null,
      libraryId: libraryId is int ? libraryId : null,
      customFields: _customFieldsOf(body, document, notes),
    );
    _replace(updated);
    return _json(200, {
      'document': {
        ..._row(updated, searched: false),
        'content': updated.content,
        'has_archive': updated.hasArchive,
      },
      'notes': notes,
      'changed': <String>[],
    });
  }

  /// `POST /api/documents/bulk` with `action: edit`.
  ResponseBody _bulkEdit(RequestOptions options, Map<Object?, Object?> body) {
    final edit = body['edit'];
    final rawIds = body['ids'];
    if (edit is! Map || rawIds is! List) {
      return _json(400, {'error': 'Nothing to change'});
    }
    bulkEditRequests.add(edit);
    if (edit.containsKey('storagePath') &&
        archiveMode != FakeArchiveMode.builtin) {
      return _json(400, {'error': 'Storage paths are set in Paperless-ngx'});
    }
    var ok = 0;
    final failed = <Map<String, Object?>>[];
    for (final id in rawIds.whereType<int>()) {
      final document = _document(id);
      if (document == null) {
        failed.add({'id': id, 'error': 'Document not found'});
        continue;
      }
      if (failEditIds.contains(id) ||
          _denyUnlessWritable(options, document) != null) {
        failed.add({'id': id, 'error': 'Not allowed to change this document'});
        continue;
      }
      final storagePath = _storagePathOf(edit, document);
      if (storagePath is String) {
        failed.add({'id': id, 'error': storagePath});
        continue;
      }
      final add = edit['addTags'];
      final remove = edit['removeTags'];
      final removed = remove is List
          ? remove.whereType<String>().toSet()
          : const <String>{};
      final added = {
        ...document.tags,
        if (add is List)
          for (final name in add.whereType<String>()) _resolve('tags', name),
      };
      _replace(
        document.edited(
          tags: [
            for (final id in added)
              if (!tags.any((t) => t.id == id && removed.contains(t.name))) id,
          ],
          correspondent: _resolveField(edit, 'correspondent', 'correspondents'),
          documentType: _resolveField(edit, 'documentType', 'document-types'),
          storagePath: storagePath,
        ),
      );
      ok++;
    }
    return _json(200, {'ok': ok, 'failed': failed, 'ref': 'bulk:fake'});
  }
}

final _documentEditRoutes = [
  _Route('PATCH', r'/api/documents/(\d+)', 'write', (fake, options, m) {
    return fake._editDocument(options, int.parse(m.group(1)!));
  }),
  // One route for every bulk action; restoring belongs to the Trash.
  _Route('POST', r'/api/documents/bulk', 'write', (fake, options, _) {
    final body = options.data;
    if (body is! Map || body['action'] is! String) {
      return _json(400, {'error': 'Invalid bulk request'});
    }
    if (body['action'] == 'restore') return fake._bulkRestore(body);
    if (body['action'] == 'edit') return fake._bulkEdit(options, body);
    return _json(400, {'error': 'Unsupported bulk action'});
  }),
];
