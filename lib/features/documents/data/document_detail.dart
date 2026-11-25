import 'document.dart';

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
  });

  /// The name of the file as it was uploaded, for example `scan.pdf`.
  final String? originalFileName;

  /// Parses the detail; null when [json] has no id.
  static DocumentDetail? tryParse(Object? json) {
    final row = DocumentRow.tryParse(json);
    if (row == null) return null;
    final name = (json as Map)['original_file_name'];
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
    );
  }
}
