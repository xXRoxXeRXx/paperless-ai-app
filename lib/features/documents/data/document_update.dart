import 'document_detail.dart';
import 'document_metadata.dart';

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

/// What a [CustomFieldEdit] does to one Custom Field of a Document.
enum CustomFieldEditKind {
  /// Sets the value, adding the field when the Document lacks it.
  set,

  /// Keeps the field on the Document without a value (Paperless-ngx only).
  clear,

  /// Takes the field off the Document (Paperless-ngx only).
  remove,
}

/// One change to a Custom Field of a Document. Its [field] definition goes
/// along so each repository can send what its Instance takes: Paperless-AI
/// by name and as text, Paperless-ngx by id with the typed value.
class CustomFieldEdit {
  /// Sets [field] to [value], given as Paperless-ngx stores it: a `String`
  /// for `string`, `longtext` and `url`, `YYYY-MM-DD` for `date`, an
  /// amount such as `EUR12.50` for `monetary`, the option id for `select`,
  /// an `int` for `integer`, a `double` for `float` and a `bool` for
  /// `boolean`.
  const CustomFieldEdit.set(this.field, Object this.value)
    : kind = CustomFieldEditKind.set;

  const CustomFieldEdit.clear(this.field)
    : kind = CustomFieldEditKind.clear,
      value = null;

  const CustomFieldEdit.remove(this.field)
    : kind = CustomFieldEditKind.remove,
      value = null;

  final CustomFieldDefinition field;
  final CustomFieldEditKind kind;

  /// The new value of a [CustomFieldEditKind.set]; null otherwise.
  final Object? value;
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
    this.customFields,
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

  /// The Custom Fields to set, clear or remove, one edit per field; the
  /// Document's other Custom Fields stay as they are.
  final List<CustomFieldEdit>? customFields;

  bool get isEmpty =>
      title == null &&
      created == null &&
      correspondent == null &&
      documentType == null &&
      storagePath == null &&
      tags == null &&
      libraryId == null &&
      (customFields?.isEmpty ?? true);
}

/// A Document as the Instance saved it after an update, with what the
/// Instance [notes] about it, such as a Custom Field value it did not
/// take (Paperless-AI saves the rest and names the dropped value there).
class DocumentUpdateResult {
  const DocumentUpdateResult(this.document, {this.notes = const []});

  final DocumentDetail document;
  final List<String> notes;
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
