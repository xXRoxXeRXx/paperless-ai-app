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

// How the Paperless-ngx API (v9) writes Documents and their metadata, and
// how the app's domain models map onto it. Only the Paperless-ngx
// repositories use this.

/// The `fields` of `GET /api/documents/` that [parsePaperlessNgxDocumentRow]
/// reads. Asking for only these leaves out each Document's content, notes
/// and permissions, which make a page many times larger. A full-text
/// search's `__search_hit__` comes with them anyway.
const paperlessNgxDocumentRowFields =
    'id,title,created,added,correspondent,document_type,storage_path,tags,'
    'mime_type,page_count,user_can_change';

/// One entry of `GET /api/documents/`; null when [json] has no id.
///
/// `created` is a plain date in API v9; the deprecated `created_date` is
/// not read. A full-text search adds `__search_hit__`, whose highlights
/// become the [DocumentRow.snippet].
DocumentRow? parsePaperlessNgxDocumentRow(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  if (id is! int) return null;
  final title = json['title'];
  final tags = json['tags'];
  final hit = json['__search_hit__'];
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
    snippet: paperlessNgxSnippet(hit is Map ? hit['highlights'] : null),
    userCanChange: switch (json['user_can_change']) {
      final bool may => may,
      _ => null,
    },
  );
}

/// The highlights of a Paperless-ngx search hit as a snippet: its
/// `<span class="match">` marks become `<mark>`, any other markup is
/// dropped. Null when there is nothing to show.
String? paperlessNgxSnippet(Object? highlights) {
  if (highlights is! String) return null;
  final marked = highlights
      .replaceAll(RegExp(r'<span class="match">'), '\u0000')
      .replaceAll(RegExp(r'</span>'), '\u0001')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll('\u0000', '<mark>')
      .replaceAll('\u0001', '</mark>')
      .trim();
  return marked.isEmpty ? null : marked;
}

/// `GET /api/documents/<id>/`; null when [json] has no id.
DocumentDetail? parsePaperlessNgxDocumentDetail(Object? json) {
  final row = parsePaperlessNgxDocumentRow(json);
  if (row == null) return null;
  final map = json as Map;
  final name = map['original_file_name'];
  final archived = map['archived_file_name'];
  final rawContent = map['content'];
  final content = rawContent is String ? rawContent.trim() : '';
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
    userCanChange: row.userCanChange,
    originalFileName: name is String && name.isNotEmpty ? name : null,
    content: content.isEmpty ? null : content,
    hasArchive: archived is String && archived.isNotEmpty,
    noteCount: switch ((map['note_count'], map['notes'])) {
      (final int count, _) when count >= 0 => count,
      (_, final List notes) => notes.length,
      _ => null,
    },
    customFields: [
      if (rawFields is List)
        for (final field in rawFields)
          if (field is Map && field['field'] is int)
            DocumentCustomFieldValue(
              fieldId: field['field'] as int,
              value: field['value'],
            ),
    ],
  );
}

/// The answer of `/api/documents/<id>/notes/`: a list of notes, newest
/// first. Some failures come as 200 with `{"error": …}`, thrown as
/// [BadRequestError]; anything else but a list is [NotPaperlessAiError].
List<DocumentNote> parsePaperlessNgxNotes(Object? json) {
  if (json is Map && json['error'] != null) {
    throw BadRequestError(statusCode: 200, message: '${json['error']}');
  }
  if (json is! List) throw const NotPaperlessAiError();
  return [for (final item in json) ?parsePaperlessNgxNote(item)];
}

/// One note; null without id, text or creation time. The author is shown
/// by `first_name last_name`, else by username. Paperless-ngx tells no
/// per-note delete permission, so [DocumentNote.canDelete] is true and the
/// Capabilities decide.
DocumentNote? parsePaperlessNgxNote(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final text = json['note'];
  final created = json['created'];
  final createdAt = created is String ? DateTime.tryParse(created) : null;
  if (id is! int || text is! String || createdAt == null) return null;
  final user = json['user'];
  DocumentNoteUser? author;
  if (user is Map && user['id'] is int && user['username'] is String) {
    String part(String key) => switch (user[key]) {
      final String s => s.trim(),
      _ => '',
    };
    final name = '${part('first_name')} ${part('last_name')}'.trim();
    author = DocumentNoteUser(
      id: user['id'] as int,
      username: user['username'] as String,
      displayName: name.isEmpty ? null : name,
    );
  }
  return DocumentNote(
    id: id,
    text: text,
    createdAt: createdAt,
    author: author?.displayName ?? author?.username,
    user: author,
    canDelete: true,
  );
}

/// A tag, correspondent, document type or storage path; null without id
/// or name.
///
/// `document_count` counts the Documents the user may see, across the
/// whole Instance.
MetadataItem? parsePaperlessNgxMetadataItem(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! int || name is! String) return null;
  return MetadataItem(
    id: id,
    name: name,
    documentCount: _int(json['document_count']),
    color: _parseColor(json['color']),
    userCanChange: switch (json['user_can_change']) {
      final bool may => may,
      _ => null,
    },
    childCount: _descendants(json['children']),
  );
}

/// How many tags [children] (a tag's `children` on Paperless-ngx 3.x)
/// holds at any depth: entries may be ids or tags with children of their
/// own.
int _descendants(Object? children) {
  if (children is! List) return 0;
  var count = 0;
  for (final child in children) {
    count += 1 + (child is Map ? _descendants(child['children']) : 0);
  }
  return count;
}

/// The `custom_fields` list of a Document `PATCH`, which replaces the
/// Document's: the [current] values in their order with [edits] applied
/// (a cleared value is `null`, a removed field left out), then the fields
/// the edits add, with their value or, cleared again, with `null`.
List<Map<String, Object?>> paperlessNgxCustomFieldsJson(
  List<DocumentCustomFieldValue> current,
  List<CustomFieldEdit> edits,
) {
  final byField = {for (final edit in edits) edit.field.id: edit};
  final fields = <Map<String, Object?>>[];
  final seen = <int>{};
  void add(int field, Object? value) {
    if (seen.add(field)) fields.add({'field': field, 'value': value});
  }

  for (final value in current) {
    switch (byField[value.fieldId]) {
      case null:
        add(value.fieldId, value.value);
      case CustomFieldEdit(kind: CustomFieldEditKind.remove):
        seen.add(value.fieldId);
      case final edit:
        add(value.fieldId, edit.value);
    }
  }
  for (final edit in edits) {
    if (edit.kind != CustomFieldEditKind.remove) {
      add(edit.field.id, edit.value);
    }
  }
  return fields;
}

/// The Custom Field whose value Paperless-ngx refused in a `400` [body]
/// such as `{"custom_fields": [{}, {"value": ["…"]}]}`, which has one
/// entry per item of the [sent] list; null when it names none.
int? rejectedPaperlessNgxCustomField(
  Object? body,
  List<Map<String, Object?>> sent,
) {
  final errors = body is Map ? body['custom_fields'] : null;
  if (errors is! List) return null;
  for (final (index, entry) in errors.indexed) {
    final failed = switch (entry) {
      Map() => entry.isNotEmpty,
      List() => entry.isNotEmpty,
      String() => true,
      _ => false,
    };
    if (failed && index < sent.length) return sent[index]['field'] as int?;
  }
  return null;
}

/// A Custom Field definition; null without id, name or data type.
CustomFieldDefinition? parsePaperlessNgxCustomFieldDefinition(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  final type = json['data_type'];
  if (id is! int || name is! String || type is! String) return null;
  final extra = json['extra_data'];
  final currency = extra is Map ? extra['default_currency'] : null;
  final options = extra is Map ? extra['select_options'] : null;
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
  );
}

/// Filter counts from the global `document_count` of each item: exact for
/// an unfiltered [query], otherwise only an upper bound, used when exact
/// counts cannot be read. [total] is the number of Documents [query]
/// matches, which the list reports exactly.
DocumentFacets paperlessNgxFacets(
  DocumentMetadata metadata,
  DocumentQuery query, {
  required int? total,
}) {
  Map<int, int> counts(List<MetadataItem> items) => {
    for (final item in items) item.id: ?item.documentCount,
  };
  final unfiltered = !paperlessNgxQueryIsFiltered(query);
  return DocumentFacets(
    tags: counts(metadata.tags),
    correspondents: counts(metadata.correspondents),
    documentTypes: counts(metadata.documentTypes),
    total: total,
    approximate: !unfiltered,
    totalApproximate: false,
  );
}

/// Whether [query] narrows the Documents down; its sort does not.
bool paperlessNgxQueryIsFiltered(DocumentQuery query) =>
    query.copyWith(sort: DocumentSort.newestCreated) != const DocumentQuery();

/// Exact filter counts from `POST /api/documents/selection_data/`, or the
/// `selection_data` of an API v10 list page:
/// `selected_tags`, `selected_correspondents` and
/// `selected_document_types` as `[{id, document_count}]`. Null when the
/// answer has none of them.
DocumentFacets? parsePaperlessNgxSelectionData(Object? json, {int? total}) {
  if (json is! Map) return null;
  Map<int, int>? counts(String key) {
    final list = json[key];
    if (list is! List) return null;
    return {
      for (final item in list)
        if (item is Map && item['id'] is int && item['document_count'] is int)
          item['id'] as int: item['document_count'] as int,
    };
  }

  final tags = counts('selected_tags');
  final correspondents = counts('selected_correspondents');
  final documentTypes = counts('selected_document_types');
  if (tags == null && correspondents == null && documentTypes == null) {
    return null;
  }
  return DocumentFacets(
    tags: tags ?? const {},
    correspondents: correspondents ?? const {},
    documentTypes: documentTypes ?? const {},
    total: total,
  );
}

/// The `ordering` parameter for [sort], for example `-created`.
String paperlessNgxOrdering(DocumentSort sort) {
  final field = switch (sort.field) {
    DocumentSortField.created => 'created',
    DocumentSortField.added => 'added',
    DocumentSortField.title => 'title',
  };
  return '${sort.descending ? '-' : ''}$field';
}

/// The parameters of `GET /api/documents/` for [query], leaving out empty
/// ones; paging parameters are added by the client.
///
/// In API v9 `created` is a plain date, filtered with `created__gte` and
/// `created__lte`; `added` is a date-time, filtered by its day with
/// `added__date__gte` and `added__date__lte`. Paperless-ngx has no
/// Libraries, so [DocumentQuery.libraryId] is ignored.
Map<String, String> paperlessNgxDocumentQueryParameters(DocumentQuery query) {
  String ids(List<int> values) => values.join(',');
  final text = query.text.trim();
  return {
    'ordering': paperlessNgxOrdering(query.sort),
    if (text.isNotEmpty) 'query': text,
    if (!query.tags.isEmpty) 'tags__id__all': ids(query.tags.ids),
    if (query.correspondentIds.isNotEmpty)
      'correspondent__id__in': ids(query.correspondentIds),
    if (query.documentTypeIds.isNotEmpty)
      'document_type__id__in': ids(query.documentTypeIds),
    if (query.storagePathIds.isNotEmpty)
      'storage_path__id__in': ids(query.storagePathIds),
    if (query.created.from case final from?)
      'created__gte': DayRange.format(from),
    if (query.created.to case final to?) 'created__lte': DayRange.format(to),
    if (query.added.from case final from?)
      'added__date__gte': DayRange.format(from),
    if (query.added.to case final to?) 'added__date__lte': DayRange.format(to),
  };
}

int? _int(Object? value) => value is int ? value : null;

String? _string(Object? value) => value is String ? value : null;

/// A CSS colour such as `#a6cee3`, fully opaque; null for anything else.
Color? _parseColor(Object? css) {
  final hex = RegExp(r'^#([0-9a-fA-F]{6})$')
      .firstMatch(css is String ? css : '');
  if (hex == null) return null;
  return Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16));
}
