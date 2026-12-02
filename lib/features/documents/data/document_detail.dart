import 'document.dart';

/// One Custom Field value of a Document: the definition's id and the raw
/// value as the Instance sent it (text, number, boolean, list of ids or
/// null). Its meaning comes from the matching `CustomFieldDefinition`.
class DocumentCustomFieldValue {
  const DocumentCustomFieldValue({required this.fieldId, this.value});

  final int fieldId;
  final Object? value;

  static DocumentCustomFieldValue? tryParse(Object? json) {
    if (json is! Map) return null;
    final field = json['field'];
    if (field is! int) return null;
    return DocumentCustomFieldValue(fieldId: field, value: json['value']);
  }
}

/// One Document as `GET /api/documents/<id>` returns it: the row fields
/// plus what only the detail carries.
class DocumentDetail extends DocumentRow {
  const DocumentDetail({
    required super.id,
    required super.title,
    super.created,
    super.added,
    super.correspondentId,
    super.documentTypeId,
    super.tagIds,
    super.mimeType,
    super.pageCount,
    super.status,
    super.libraryId,
    this.originalFileName,
    this.content,
    this.hasArchive = false,
    this.noteCount,
    this.customFields = const [],
  });

  /// The name of the file as it was uploaded, for example `scan.pdf`.
  final String? originalFileName;

  /// The extracted text of the Document; null when empty or not yet extracted.
  final String? content;

  /// `has_archive`: an archived PDF exists beside the original file, so a
  /// Share Link may hand out either.
  final bool hasArchive;

  /// `note_count`: number of notes on the Document (Paperless-AI 4.8.1+
  /// Built-in Archive); null when absent.
  final int? noteCount;

  /// `custom_fields`: the Document's Custom Field values, in the order the
  /// Instance sent them.
  final List<DocumentCustomFieldValue> customFields;

  /// Parses the detail; null when [json] has no id.
  static DocumentDetail? tryParse(Object? json) {
    final row = DocumentRow.tryParse(json);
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
          for (final field in rawFields)
            ?DocumentCustomFieldValue.tryParse(field),
      ],
    );
  }
}
