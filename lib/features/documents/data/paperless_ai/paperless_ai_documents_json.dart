import 'dart:ui' show Color;

import '../../../../core/clock/iso_day.dart';
import '../../../../core/instance/instance_error.dart';
import '../document.dart';
import '../document_detail.dart';
import '../document_facets.dart';
import '../document_metadata.dart';
import '../document_note.dart';
import '../document_query.dart';
import '../document_update.dart';
import '../semantic_match.dart';
import '../share_link.dart';

// How the Paperless-AI API writes Documents and their metadata, and how the
// app's domain models map onto it. Only the Paperless-AI repositories use
// this; the domain models know nothing of the wire format.

/// A Processing Status as the Paperless-AI API writes it; null for pending
/// or anything unknown.
ProcessingStatus? parsePaperlessAiProcessingStatus(Object? value) =>
    switch (value) {
      'processed' => ProcessingStatus.processed,
      'failed' => ProcessingStatus.failed,
      'skipped' => ProcessingStatus.skipped,
      _ => null,
    };

/// One row of `GET /api/documents`; null when [json] has no id.
DocumentRow? parsePaperlessAiDocumentRow(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  if (id is! int) return null;
  final title = json['title'];
  final tags = json['tags'];
  return DocumentRow(
    id: id,
    title: title is String ? title : '',
    created: tryParseIsoDateOrDay(json['created']),
    added: tryParseIsoDateOrDay(json['added']),
    correspondentId: _int(json['correspondent']),
    documentTypeId: _int(json['document_type']),
    storagePathId: _int(json['storage_path']),
    tagIds: [
      if (tags is List)
        for (final tag in tags) ?_int(tag),
    ],
    mimeType: _string(json['mime_type']),
    pageCount: _int(json['page_count']),
    status: parsePaperlessAiProcessingStatus(json['status']),
    libraryId: _int(json['library_id']),
    snippet: _string(json['snippet']),
  );
}

/// One Custom Field value of a Document; null when it names no field.
DocumentCustomFieldValue? parsePaperlessAiCustomFieldValue(Object? json) {
  if (json is! Map) return null;
  final field = json['field'];
  if (field is! int) return null;
  return DocumentCustomFieldValue(fieldId: field, value: json['value']);
}

/// `GET /api/documents/<id>`; null when [json] has no id.
DocumentDetail? parsePaperlessAiDocumentDetail(Object? json) {
  final row = parsePaperlessAiDocumentRow(json);
  if (row == null) return null;
  final map = json as Map;
  final name = map['original_file_name'];
  final rawContent = map['content'];
  final trimmedContent = rawContent is String ? rawContent.trim() : null;
  final rawNoteCount = map['note_count'];
  final rawFields = map['custom_fields'];
  return DocumentDetail(
    id: row.id,
    title: row.title,
    created: row.created,
    added: row.added,
    correspondentId: row.correspondentId,
    documentTypeId: row.documentTypeId,
    storagePathId: row.storagePathId,
    tagIds: row.tagIds,
    mimeType: row.mimeType,
    pageCount: row.pageCount,
    status: row.status,
    libraryId: row.libraryId,
    originalFileName: name is String && name.isNotEmpty ? name : null,
    content: trimmedContent != null && trimmedContent.isNotEmpty
        ? trimmedContent
        : null,
    hasArchive: map['has_archive'] == true,
    noteCount: rawNoteCount is int && rawNoteCount >= 0 ? rawNoteCount : null,
    customFields: [
      if (rawFields is List)
        for (final field in rawFields) ?parsePaperlessAiCustomFieldValue(field),
    ],
  );
}

/// A tag, correspondent or document type; null without id or name.
MetadataItem? parsePaperlessAiMetadataItem(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String) return null;
  final count = json['document_count'];
  final library = json['library_id'];
  return MetadataItem(
    id: id,
    name: name,
    documentCount: count is int ? count : null,
    libraryId: library is int ? library : null,
    color: _parseColor(json['color']),
  );
}

/// One `StoragePathInfo` of `GET /api/storage-paths`; null without id or
/// name. Its template is not read: the app shows names only.
MetadataItem? parsePaperlessAiStoragePath(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String) return null;
  return MetadataItem(
    id: id,
    name: name,
    documentCount: _int(json['documentCount']),
    libraryId: _int(json['libraryId']),
  );
}

/// The storage paths of a `GET /api/storage-paths` answer.
List<MetadataItem> parsePaperlessAiStoragePaths(Object? json) => [
  if (json is List)
    for (final item in json) ?parsePaperlessAiStoragePath(item),
];

/// A Custom Field definition; null without id, name or data type.
CustomFieldDefinition? parsePaperlessAiCustomFieldDefinition(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  final type = json['data_type'];
  if (id is! int || name is! String || type is! String) return null;
  final extra = json['extra_data'];
  final currency = extra is Map ? extra['default_currency'] : null;
  final options = extra is Map ? extra['select_options'] : null;
  final library = json['library_id'];
  return CustomFieldDefinition(
    id: id,
    name: name,
    dataType: type,
    defaultCurrency: currency is String && currency.isNotEmpty
        ? currency
        : null,
    selectOptions: [
      if (options is List)
        for (final (index, option) in options.indexed)
          if (option is String)
            CustomFieldSelectOption(id: '$index', label: option)
          else if (option is Map && option['label'] is String)
            CustomFieldSelectOption(
              id: '${option['id'] ?? index}',
              label: option['label'] as String,
            ),
    ],
    libraryId: library is int ? library : null,
  );
}

/// `GET /api/metadata`.
DocumentMetadata parsePaperlessAiDocumentMetadata(Object? json) {
  List<MetadataItem> items(String key) {
    final list = json is Map ? json[key] : null;
    return [
      if (list is List)
        for (final item in list) ?parsePaperlessAiMetadataItem(item),
    ];
  }

  return DocumentMetadata(
    tags: items('tags'),
    correspondents: items('correspondents'),
    documentTypes: items('documentTypes'),
    customFields: [
      if (json is Map && json['customFields'] is List)
        for (final item in json['customFields'] as List)
          ?parsePaperlessAiCustomFieldDefinition(item),
    ],
  );
}

/// `GET /api/documents/facets`.
DocumentFacets parsePaperlessAiDocumentFacets(Object? json) {
  Map<int, int> counts(String key) {
    final list = json is Map ? json[key] : null;
    return {
      if (list is List)
        for (final item in list)
          if (item is Map && item['id'] is int && item['count'] is int)
            item['id'] as int: item['count'] as int,
    };
  }

  final total = json is Map ? json['total'] : null;
  return DocumentFacets(
    tags: counts('tags'),
    correspondents: counts('correspondents'),
    documentTypes: counts('documentTypes'),
    total: total is int ? total : null,
    approximate: json is Map && json['approximate'] == true,
  );
}

/// The name of [field] in the Paperless-AI `sort` parameter.
String _sortFieldParam(DocumentSortField field) => switch (field) {
  DocumentSortField.created => 'created',
  DocumentSortField.added => 'added',
  DocumentSortField.title => 'title',
};

/// The value of the `sort` parameter for [sort], for example `-created`.
String paperlessAiSortParam(DocumentSort sort) =>
    '${sort.descending ? '-' : ''}${_sortFieldParam(sort.field)}';

/// The parameters for `GET /api/documents` (and its facets) for [query],
/// leaving out empty ones. Paging parameters are added by the caller.
Map<String, String> paperlessAiDocumentQueryParameters(DocumentQuery query) {
  String ids(List<int> values) => values.join(',');
  final trimmed = query.text.trim();
  return {
    'sort': paperlessAiSortParam(query.sort),
    if (trimmed.isNotEmpty) 'q': trimmed,
    if (!query.tags.isEmpty) 'tags': ids(query.tags.ids),
    if (query.correspondentIds.isNotEmpty)
      'correspondent': ids(query.correspondentIds),
    if (query.documentTypeIds.isNotEmpty)
      'documentType': ids(query.documentTypeIds),
    // Paperless-AI filters by one storage path.
    if (query.storagePathIds.isNotEmpty)
      'storagePath': '${query.storagePathIds.first}',
    if (query.created.from case final from?)
      'createdFrom': DayRange.format(from),
    if (query.created.to case final to?) 'createdTo': DayRange.format(to),
    if (query.added.from case final from?) 'addedFrom': DayRange.format(from),
    if (query.added.to case final to?) 'addedTo': DayRange.format(to),
    if (query.libraryId != null) 'library': '${query.libraryId}',
  };
}

/// The body of `PATCH /api/documents/<id>` for [update].
Map<String, Object?> paperlessAiDocumentUpdateJson(DocumentUpdate update) => {
  'title': ?update.title,
  if (update.created case final created?) 'created': formatIsoDay(created),
  if (update.correspondent case final change?) 'correspondent': change.name,
  if (update.documentType case final change?) 'documentType': change.name,
  if (update.storagePath case final change?) 'storagePath': change.id,
  'tags': ?update.tags,
  'libraryId': ?update.libraryId,
  if (update.customFields case final edits? when edits.isNotEmpty)
    'customFields': [
      for (final edit in edits)
        if (edit.kind == CustomFieldEditKind.set)
          {
            'field_name': edit.field.name,
            'value': paperlessAiCustomFieldText(edit.field, edit.value!),
          },
    ],
};

/// A Custom Field [value] (as Paperless-ngx stores it, see
/// [CustomFieldEdit.set]) as the text Paperless-AI converts by the
/// field's type: `true` / `false`, numbers with a dot, `YYYY-MM-DD`,
/// `EUR12.50`, and a `select` option by its label.
String paperlessAiCustomFieldText(CustomFieldDefinition field, Object value) =>
    (field.dataType == 'select' ? field.optionLabel(value) : null) ?? '$value';

/// The `edit` object of `POST /api/documents/bulk` for [edit].
Map<String, Object?> paperlessAiBulkEditJson(DocumentBulkEdit edit) => {
  if (edit.addTags.isNotEmpty) 'addTags': edit.addTags,
  if (edit.removeTags.isNotEmpty) 'removeTags': edit.removeTags,
  if (edit.correspondent case final change?) 'correspondent': change.name,
  if (edit.documentType case final change?) 'documentType': change.name,
  if (edit.storagePath case final change?) 'storagePath': change.id,
};

/// The answer of `POST /api/documents/bulk` for a bulk edit of [ids];
/// throws [NotPaperlessAiError] for anything that is no bulk result.
DocumentBulkEditResult parsePaperlessAiBulkEditResult(
  List<int> ids,
  Object? json,
) {
  if (json is! Map || json['ok'] is! int) throw const NotPaperlessAiError();
  final failed = <int>[];
  String? firstError;
  final list = json['failed'];
  if (list is List) {
    for (final item in list) {
      if (item is! Map || item['id'] is! int) continue;
      failed.add(item['id'] as int);
      final error = item['error'];
      if (firstError == null && error is String) firstError = error;
    }
  }
  return DocumentBulkEditResult(
    succeeded: [
      for (final id in ids)
        if (!failed.contains(id)) id,
    ],
    failed: failed,
    firstError: firstError,
  );
}

/// One source of `POST /api/rag/search`; null without a Document id.
SemanticMatch? parsePaperlessAiSemanticMatch(Object? json) {
  if (json is! Map) return null;
  final id = json['documentId'];
  if (id is! int) return null;
  final title = json['title'];
  final snippet = json['snippet'];
  final correspondent = json['correspondent'];
  final created = json['created'];
  return SemanticMatch(
    documentId: id,
    title: title is String ? title : '',
    snippet: snippet is String ? snippet : '',
    correspondent: correspondent is String ? correspondent : null,
    created: created is String ? DateTime.tryParse(created) : null,
  );
}

/// The sources of a `POST /api/rag/search` answer, in the Instance's order
/// (most relevant first).
List<SemanticMatch> parsePaperlessAiSemanticMatches(Object? json) {
  final sources = json is Map ? json['sources'] : null;
  return [
    if (sources is List)
      for (final source in sources) ?parsePaperlessAiSemanticMatch(source),
  ];
}

/// The `user` object of a note; null without id or username.
DocumentNoteUser? parsePaperlessAiNoteUser(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final username = json['username'];
  if (id is! int || username is! String || username.isEmpty) return null;
  final displayName = json['displayName'];
  return DocumentNoteUser(
    id: id,
    username: username,
    displayName: displayName is String && displayName.isNotEmpty
        ? displayName
        : null,
  );
}

/// One note of `GET /api/documents/<id>/notes`; null when it lacks an id,
/// text or creation time.
DocumentNote? parsePaperlessAiNote(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final text = json['text'];
  final createdAt = _epochMillis(json['createdAt']);
  if (id is! int || text is! String || createdAt == null) return null;
  final user = parsePaperlessAiNoteUser(json['user']);
  final rawAuthor = json['author'];
  final author = rawAuthor is String && rawAuthor.isNotEmpty
      ? rawAuthor
      : user?.displayName ?? user?.username;
  return DocumentNote(
    id: id,
    text: text,
    createdAt: createdAt,
    author: author,
    user: user,
    canDelete: json['canDelete'] == true,
  );
}

/// The notes in a notes answer, in the Instance's order.
List<DocumentNote> parsePaperlessAiNotes(Object? json) => [
  if (json is List)
    for (final item in json) ?parsePaperlessAiNote(item),
];

/// A `fileVersion` as the Paperless-AI API writes it.
ShareLinkFileVersion parsePaperlessAiFileVersion(Object? value) =>
    value == 'original'
    ? ShareLinkFileVersion.original
    : ShareLinkFileVersion.archive;

/// One `ShareLinkInfo` (or `ShareLinkListItem`); null when it lacks an id,
/// a Document, a creation time or an `http(s)` URL.
ShareLink? parsePaperlessAiShareLink(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final documentId = json['documentId'];
  final createdAt = _epochMillis(json['createdAt']);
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
    expiresAt: _epochMillis(json['expiresAt']),
    expired: json['expired'] == true,
    fileVersion: parsePaperlessAiFileVersion(json['fileVersion']),
    downloads: downloads is int && downloads > 0 ? downloads : 0,
    lastAccessAt: _epochMillis(json['lastAccessAt']),
    documentTitle: documentTitle is String && documentTitle.isNotEmpty
        ? documentTitle
        : null,
    libraryId: libraryId is int ? libraryId : null,
  );
}

int? _int(Object? value) => value is int ? value : null;

String? _string(Object? value) => value is String ? value : null;

/// An epoch-milliseconds timestamp as UTC; null when absent.
DateTime? _epochMillis(Object? value) => value is num
    ? DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
    : null;

/// A CSS colour such as `#a6cee3`, fully opaque; null for anything else.
Color? _parseColor(Object? css) {
  final hex = RegExp(r'^#([0-9a-fA-F]{6})$')
      .firstMatch(css is String ? css : '');
  if (hex == null) return null;
  return Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16));
}
