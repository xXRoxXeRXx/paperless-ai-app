/// A new correspondent or document type for a Document: the item called
/// [name], or none when [name] is null.
class MetadataChange {
  const MetadataChange(this.name);

  final String? name;
}

/// A new storage path for one or many Documents: the storage path with
/// [id], or none when [id] is null. Storage paths go by id, as both
/// Instance Types take them: they are picked from a list, never created.
class StoragePathChange {
  const StoragePathChange(this.id);

  final int? id;
}

/// A change to the metadata of one Document, for
/// `PATCH /api/documents/<id>`. Fields left null stay as they are.
///
/// Tags, correspondents and document types go by name: the Instance looks
/// them up in the Document's Library (and creates a name it does not
/// know).
class DocumentUpdate {
  const DocumentUpdate({
    this.title,
    this.created,
    this.correspondent,
    this.documentType,
    this.storagePath,
    this.tags,
    this.libraryId,
  });

  final String? title;

  /// The day the Document was created; the time of day is ignored.
  final DateTime? created;
  final MetadataChange? correspondent;
  final MetadataChange? documentType;
  final StoragePathChange? storagePath;

  /// The full set of tag names the Document should carry.
  final List<String>? tags;

  /// The Library to move the Document to (Built-in Archive only).
  final int? libraryId;

  bool get isEmpty =>
      title == null &&
      created == null &&
      correspondent == null &&
      documentType == null &&
      storagePath == null &&
      tags == null &&
      libraryId == null;
}

/// One change applied to many Documents at once, for
/// `POST /api/documents/bulk` with `action: edit`. Names are looked up in
/// each Document's Library.
class DocumentBulkEdit {
  const DocumentBulkEdit({
    this.addTags = const [],
    this.removeTags = const [],
    this.correspondent,
    this.documentType,
    this.storagePath,
  });

  final List<String> addTags;
  final List<String> removeTags;
  final MetadataChange? correspondent;
  final MetadataChange? documentType;
  final StoragePathChange? storagePath;
}

/// Outcome of a bulk edit: the Documents the Instance changed (or found
/// nothing to change on) and those it could not change.
class DocumentBulkEditResult {
  const DocumentBulkEditResult({
    required this.succeeded,
    required this.failed,
    this.firstError,
    this.failure,
  });

  final List<int> succeeded;
  final List<int> failed;

  /// Why the first failed Document could not be changed, as the Instance
  /// said it.
  final String? firstError;

  /// Why every Document failed, when the Instance refused the edit as a
  /// whole (Paperless-ngx is all or nothing); shown translated instead of
  /// [firstError].
  final Object? failure;

  bool get allSucceeded => failed.isEmpty;
}
