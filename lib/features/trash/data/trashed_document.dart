import '../../documents/data/document.dart';

/// One soft-deleted Document listed by `GET /api/trash`.
class TrashedDocument {
  const TrashedDocument({
    required this.document,
    this.deletedAt,
    this.deletedBy,
    this.purgeAt,
  });

  final DocumentRow document;

  /// When the Document was moved to Trash.
  final DateTime? deletedAt;

  /// Username of who deleted the Document, when known.
  final String? deletedBy;

  /// When the Instance will permanently delete the Document automatically.
  final DateTime? purgeAt;

  int get id => document.id;
  String get title => document.title;
  DateTime? get created => document.created;
  int? get correspondentId => document.correspondentId;
  int? get libraryId => document.libraryId;

  /// Parses one row of `GET /api/trash`; null when it has no valid Document id.
  static TrashedDocument? tryParse(Object? json) {
    if (json is! Map) return null;
    final document = DocumentRow.tryParse(json);
    if (document == null) return null;
    final deletedBy = json['deletedBy'];
    return TrashedDocument(
      document: document,
      deletedAt: _parseTimestamp(json['deletedAt']),
      deletedBy: deletedBy is String && deletedBy.trim().isNotEmpty
          ? deletedBy.trim()
          : null,
      purgeAt: _parseTimestamp(json['purgeAt']),
    );
  }

  static DateTime? _parseTimestamp(Object? value) {
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal();
    }
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }
}

/// One Document that failed during a restore or purge request.
class TrashActionFailure {
  const TrashActionFailure({required this.id, required this.error});

  final int id;
  final String error;

  static TrashActionFailure? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final error = json['error'];
    if (id is! int) return null;
    return TrashActionFailure(id: id, error: error is String ? error : '');
  }
}

/// Outcome of restoring or permanently deleting one or more trashed Documents.
class TrashActionResult {
  const TrashActionResult({required this.succeeded, required this.failed});

  final List<int> succeeded;
  final List<TrashActionFailure> failed;

  List<int> get failedIds => [for (final f in failed) f.id];
  int get total => succeeded.length + failed.length;
  bool get allSucceeded => failed.isEmpty;
  bool get noneSucceeded => succeeded.isEmpty;
}
