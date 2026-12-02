import '../../../core/clock/iso_day.dart';
import '../../../core/instance/instance_error.dart';

/// A new correspondent or document type for a Document: the item called
/// [name], or none when [name] is null.
class MetadataChange {
  const MetadataChange(this.name);

  final String? name;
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
    this.tags,
    this.libraryId,
  });

  final String? title;

  /// The day the Document was created; the time of day is ignored.
  final DateTime? created;
  final MetadataChange? correspondent;
  final MetadataChange? documentType;

  /// The full set of tag names the Document should carry.
  final List<String>? tags;

  /// The Library to move the Document to (Built-in Archive only).
  final int? libraryId;

  bool get isEmpty =>
      title == null &&
      created == null &&
      correspondent == null &&
      documentType == null &&
      tags == null &&
      libraryId == null;

  Map<String, Object?> toJson() => {
    'title': ?title,
    if (created case final created?) 'created': formatIsoDay(created),
    if (correspondent case final change?) 'correspondent': change.name,
    if (documentType case final change?) 'documentType': change.name,
    'tags': ?tags,
    'libraryId': ?libraryId,
  };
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
  });

  final List<String> addTags;
  final List<String> removeTags;
  final MetadataChange? correspondent;
  final MetadataChange? documentType;

  Map<String, Object?> toJson() => {
    if (addTags.isNotEmpty) 'addTags': addTags,
    if (removeTags.isNotEmpty) 'removeTags': removeTags,
    if (correspondent case final change?) 'correspondent': change.name,
    if (documentType case final change?) 'documentType': change.name,
  };
}

/// Outcome of a bulk edit: the Documents the Instance changed (or found
/// nothing to change on) and those it could not change.
class DocumentBulkEditResult {
  const DocumentBulkEditResult({
    required this.succeeded,
    required this.failed,
    this.firstError,
  });

  final List<int> succeeded;
  final List<int> failed;

  /// Why the first failed Document could not be changed, as the Instance
  /// said it.
  final String? firstError;

  bool get allSucceeded => failed.isEmpty;

  /// Reads the Instance's answer for a bulk edit of [ids]; throws
  /// [NotPaperlessAiError] for anything that is no bulk result.
  static DocumentBulkEditResult parse(List<int> ids, Object? json) {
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
}
