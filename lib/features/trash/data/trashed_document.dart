import '../../documents/data/document.dart';

/// One soft-deleted Document in the Trash.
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
}

/// One Document that failed during a restore or purge request.
class TrashActionFailure {
  const TrashActionFailure({required this.id, required this.error});

  final int id;
  final String error;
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

/// The trashed Documents one `TrashRepository.fetchTrash` lists, and how
/// many Documents the Trash holds in all.
class TrashPage {
  const TrashPage({required this.items, required this.total});

  final List<TrashedDocument> items;

  /// Every Document in the Trash, including those beyond [items]; never
  /// fewer than [items].
  final int total;
}
