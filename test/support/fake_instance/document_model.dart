part of '../fake_instance.dart';

/// One Document of a [FakeInstance], listed by `GET /api/documents`.
///
/// The defaults match the default [FakeInstance.tags],
/// [FakeInstance.correspondents] and [FakeInstance.documentTypes].
class FakeDocument {
  const FakeDocument(
    this.id, {
    String? title,
    this.created = '2026-10-03',
    this.added = '2026-10-04T08:12:00.000Z',
    this.correspondent = 3,
    this.documentType = 1,
    this.storagePath,
    this.tags = const [5, 7],
    this.mimeType = 'application/pdf',
    this.pageCount = 2,
    this.status = 'processed',
    this.libraryId,
    this.snippet,
    this.hasThumbnail = true,
    this.content,
    this.hasArchive = false,
    this.customFields = const {},
    String? originalFileName,
  }) : title = title ?? 'Document $id',
       originalFileName = originalFileName ?? 'scan_$id.pdf';

  final int id;
  final String title;

  /// `YYYY-MM-DD` or null.
  final String? created;

  /// ISO timestamp or null.
  final String? added;
  final int? correspondent;
  final int? documentType;

  /// `storage_path`: a storage path of [FakeInstance.storagePaths].
  final int? storagePath;
  final List<int> tags;
  final String mimeType;
  final int? pageCount;

  /// Processing Status: `processed`, `failed`, `skipped` or null.
  final String? status;

  /// The Library in the Built-in Archive. Null means Library 1 there; it is
  /// always null in Companion Mode.
  final int? libraryId;

  /// Search passage with `<mark>` highlights, sent only when set.
  final String? snippet;

  /// False answers `/thumb` with 404.
  final bool hasThumbnail;

  /// Extracted document text returned by `GET /api/documents/<id>`.
  final String? content;

  /// The name of the uploaded file.
  final String originalFileName;

  /// `has_archive`: an archived PDF exists beside the original file.
  final bool hasArchive;

  /// `custom_fields` of the detail: raw values by Custom Field id, in this
  /// order.
  final Map<int, Object?> customFields;

  /// This Document with the given metadata changed, as an edit leaves it.
  FakeDocument edited({
    String? title,
    String? created,
    Object? correspondent = keep,
    Object? documentType = keep,
    Object? storagePath = keep,
    List<int>? tags,
    int? libraryId,
    Map<int, Object?>? customFields,
  }) => FakeDocument(
    id,
    title: title ?? this.title,
    created: created ?? this.created,
    added: added,
    correspondent: identical(correspondent, keep)
        ? this.correspondent
        : correspondent as int?,
    documentType: identical(documentType, keep)
        ? this.documentType
        : documentType as int?,
    storagePath: identical(storagePath, keep)
        ? this.storagePath
        : storagePath as int?,
    tags: tags ?? this.tags,
    mimeType: mimeType,
    pageCount: pageCount,
    status: status,
    libraryId: libraryId ?? this.libraryId,
    snippet: snippet,
    hasThumbnail: hasThumbnail,
    content: content,
    hasArchive: hasArchive,
    customFields: customFields ?? this.customFields,
    originalFileName: originalFileName,
  );

  /// The default of [edited]'s nullable arguments: keeps the value.
  static const keep = Object();

  FakeDocument withStatus(String? status) => FakeDocument(
    id,
    title: title,
    created: created,
    added: added,
    correspondent: correspondent,
    documentType: documentType,
    storagePath: storagePath,
    tags: tags,
    mimeType: mimeType,
    pageCount: pageCount,
    status: status,
    libraryId: libraryId,
    snippet: snippet,
    hasThumbnail: hasThumbnail,
    content: content,
    hasArchive: hasArchive,
    customFields: customFields,
    originalFileName: originalFileName,
  );
}
