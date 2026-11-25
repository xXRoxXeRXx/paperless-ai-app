/// Processing Status of a Document on the Instance.
enum ProcessingStatus {
  processed,
  failed,
  skipped;

  static ProcessingStatus? tryParse(Object? value) => switch (value) {
    'processed' => processed,
    'failed' => failed,
    'skipped' => skipped,
    _ => null,
  };
}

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

  /// Parses one row; null when [json] has no id.
  static DocumentRow? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! int) return null;
    final title = json['title'];
    final tags = json['tags'];
    return DocumentRow(
      id: id,
      title: title is String ? title : '',
      created: _date(json['created']),
      added: _date(json['added']),
      correspondentId: _int(json['correspondent']),
      documentTypeId: _int(json['document_type']),
      tagIds: [
        if (tags is List)
          for (final tag in tags) ?_int(tag),
      ],
      mimeType: _string(json['mime_type']),
      pageCount: _int(json['page_count']),
      status: ProcessingStatus.tryParse(json['status']),
      libraryId: _int(json['library_id']),
      snippet: _string(json['snippet']),
    );
  }

  static int? _int(Object? value) => value is int ? value : null;

  static String? _string(Object? value) => value is String ? value : null;

  /// `YYYY-MM-DD` as a local day; full timestamps keep their time.
  static DateTime? _date(Object? value) {
    if (value is! String) return null;
    final day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (day != null) {
      return DateTime(
        int.parse(day.group(1)!),
        int.parse(day.group(2)!),
        int.parse(day.group(3)!),
      );
    }
    return DateTime.tryParse(value)?.toLocal();
  }
}
