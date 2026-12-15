import 'document.dart';

/// One Custom Field value of a Document: the definition's id and the raw
/// value as the Instance sent it (text, number, boolean, list of ids or
/// null). Its meaning comes from the matching `CustomFieldDefinition`.
class DocumentCustomFieldValue {
  const DocumentCustomFieldValue({required this.fieldId, this.value});

  final int fieldId;
  final Object? value;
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
    super.storagePathId,
    super.tagIds,
    super.mimeType,
    super.pageCount,
    super.status,
    super.libraryId,
    super.userCanChange,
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
}
