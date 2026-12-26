import 'package:flutter/foundation.dart';

/// What an entry in Android's file picker stands for.
enum ArchiveEntryKind {
  /// The top of an Account.
  root('root', hasId: false),
  allDocuments('all', hasId: false),
  libraries('libraries', hasId: false),
  library('library'),
  savedViews('views', hasId: false),
  savedView('view'),
  correspondents('correspondents', hasId: false),
  correspondent('correspondent'),
  documentTypes('types', hasId: false),
  documentType('type'),
  tags('tags', hasId: false),
  tag('tag'),
  document('doc');

  const ArchiveEntryKind(this.code, {this.hasId = true});

  final String code;

  /// Whether the entry names one thing on the Instance by its id.
  final bool hasId;

  bool get isFolder => this != document;
}

/// The id of an entry in Android's file picker, within one Account:
/// `<kind>`, `<kind>/<id>`, or `<kind>/<id>/<library id>` for metadata of
/// one Library. Other apps keep these ids, so their form never changes.
/// It holds nothing but ids: no title, URL or secret.
///
/// Files still on their way to the Instance have ids of their own
/// (`up/<item id>`), which are kept apart as they name no entry of the
/// Instance.
@immutable
class ArchiveEntryId {
  const ArchiveEntryId(this.kind, {this.id, this.libraryId});

  const ArchiveEntryId.document(int id)
    : this(ArchiveEntryKind.document, id: id);

  /// Null when [text] is no well-formed id: it comes from other apps.
  static ArchiveEntryId? tryParse(String text) {
    final parts = text.split('/');
    final kind = ArchiveEntryKind.values
        .where((k) => k.code == parts.first)
        .firstOrNull;
    if (kind == null) return null;
    if (!kind.hasId) return parts.length == 1 ? ArchiveEntryId(kind) : null;
    if (parts.length < 2 || parts.length > 3) return null;
    if (parts.length == 3 && !_inLibrary.contains(kind)) return null;
    final ids = [for (final part in parts.skip(1)) _number(part)];
    if (ids.contains(null)) return null;
    return ArchiveEntryId(
      kind,
      id: ids.first,
      libraryId: ids.elementAtOrNull(1),
    );
  }

  /// Kinds whose ids are only unique within one Library.
  static const _inLibrary = {
    ArchiveEntryKind.correspondent,
    ArchiveEntryKind.documentType,
    ArchiveEntryKind.tag,
  };

  static int? _number(String text) =>
      RegExp(r'^\d{1,15}$').hasMatch(text) ? int.parse(text) : null;

  final ArchiveEntryKind kind;
  final int? id;
  final int? libraryId;

  @override
  bool operator ==(Object other) =>
      other is ArchiveEntryId &&
      other.kind == kind &&
      other.id == id &&
      other.libraryId == libraryId;

  @override
  int get hashCode => Object.hash(kind, id, libraryId);

  @override
  String toString() => [kind.code, ?id, ?libraryId].join('/');
}
