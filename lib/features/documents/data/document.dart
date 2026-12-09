import '../../../core/instance/processing_status.dart';

export '../../../core/instance/processing_status.dart';

/// One Document as `GET /api/documents` lists it. Correspondent, type and
/// tags are ids; their names come from the metadata.
class DocumentRow {
  const DocumentRow({
    required this.id,
    required this.title,
    this.created,
    this.added,
    this.correspondentId,
    this.documentTypeId,
    this.tagIds = const [],
    this.mimeType,
    this.pageCount,
    this.status,
    this.libraryId,
    this.snippet,
  });

  final int id;
  final String title;

  /// The document's own date (day only).
  final DateTime? created;

  /// When it was added to the archive.
  final DateTime? added;
  final int? correspondentId;
  final int? documentTypeId;
  final List<int> tagIds;
  final String? mimeType;
  final int? pageCount;

  /// Null while the Instance has not processed it.
  final ProcessingStatus? status;

  /// The Library in the Built-in Archive; null in Companion Mode.
  final int? libraryId;

  /// The search passage with `<mark>` highlights, when the list was
  /// searched. Never render it as HTML.
  final String? snippet;
}
