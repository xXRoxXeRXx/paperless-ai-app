import 'package:flutter/foundation.dart';

import '../../../core/clock/day_range.dart';
import '../../../core/unset.dart';

export '../../../core/clock/day_range.dart';

/// [ids] with [id] added (when [picked]) or removed; the others keep their
/// order.
List<int> toggleId(List<int> ids, int id, {required bool picked}) => [
  for (final other in ids)
    if (other != id) other,
  if (picked) id,
];

/// What the Document list can be sorted by.
enum DocumentSortField { created, added, title }

/// A sort field and direction.
@immutable
class DocumentSort {
  const DocumentSort(this.field, {required this.descending});

  /// Newest created first, the Instance's default.
  static const newestCreated = DocumentSort(
    DocumentSortField.created,
    descending: true,
  );

  final DocumentSortField field;
  final bool descending;

  @override
  bool operator ==(Object other) =>
      other is DocumentSort &&
      other.field == field &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(field, descending);
}

/// The tag filter: the picked tag ids. Documents match when they carry at
/// least one of them (the Instance's `tags` parameter).
@immutable
class TagFilter {
  const TagFilter(this.ids);

  /// No tag picked.
  static const empty = TagFilter([]);

  final List<int> ids;

  bool get isEmpty => ids.isEmpty;

  /// The filter with tag [id] picked or not; [empty] once no tag is left.
  TagFilter toggled(int id, {required bool picked}) {
    final rest = toggleId(ids, id, picked: picked);
    return rest.isEmpty ? empty : TagFilter(rest);
  }

  @override
  bool operator ==(Object other) =>
      other is TagFilter && listEquals(other.ids, ids);

  @override
  int get hashCode => Object.hashAll(ids);
}

/// Which Documents the list shows and in which order: sort, keyword
/// search, filters and Library. Immutable; change it with [copyWith].
///
/// A change of query restarts the list from the first page, because the
/// Instance rejects cursors from another query.
@immutable
class DocumentQuery {
  const DocumentQuery({
    this.sort = DocumentSort.newestCreated,
    this.text = '',
    this.tags = TagFilter.empty,
    this.correspondentIds = const [],
    this.documentTypeIds = const [],
    this.storagePathIds = const [],
    this.created = DayRange.any,
    this.added = DayRange.any,
    this.libraryId,
  });

  final DocumentSort sort;

  /// Keyword search; blank means none.
  final String text;

  final TagFilter tags;

  /// Documents from one of these correspondents.
  final List<int> correspondentIds;

  /// Documents of one of these types.
  final List<int> documentTypeIds;

  /// Documents with one of these storage paths. Paperless-AI filters by
  /// one storage path only.
  final List<int> storagePathIds;

  /// When the Documents were created and added.
  final DayRange created;
  final DayRange added;

  /// One Library; null means every readable Library.
  final int? libraryId;

  /// A copy with the given fields replaced. Pass null to clear the
  /// Library.
  DocumentQuery copyWith({
    DocumentSort? sort,
    String? text,
    TagFilter? tags,
    List<int>? correspondentIds,
    List<int>? documentTypeIds,
    List<int>? storagePathIds,
    DayRange? created,
    DayRange? added,
    Object? libraryId = unset,
  }) => DocumentQuery(
    sort: sort ?? this.sort,
    text: text ?? this.text,
    tags: tags ?? this.tags,
    correspondentIds: correspondentIds ?? this.correspondentIds,
    documentTypeIds: documentTypeIds ?? this.documentTypeIds,
    storagePathIds: storagePathIds ?? this.storagePathIds,
    created: created ?? this.created,
    added: added ?? this.added,
    libraryId: identical(libraryId, unset) ? this.libraryId : libraryId as int?,
  );

  /// Whether search, a filter or a Library narrows the list: anything but
  /// the sort order. Blank search text is no search, as the Instance is
  /// sent none.
  bool get isNarrowed =>
      copyWith(sort: DocumentSort.newestCreated, text: text.trim()) !=
      const DocumentQuery();

  /// The query limited to Library [id] (null: every readable Library).
  /// Tag, correspondent, document type and storage path ids are namespaced per Library,
  /// so a change of Library drops those filters: the same id would mean
  /// another item there.
  DocumentQuery inLibrary(int? id) => id == libraryId
      ? this
      : copyWith(
          libraryId: id,
          tags: TagFilter.empty,
          correspondentIds: const [],
          documentTypeIds: const [],
          storagePathIds: const [],
        );

  @override
  bool operator ==(Object other) =>
      other is DocumentQuery &&
      other.sort == sort &&
      other.text == text &&
      other.tags == tags &&
      listEquals(other.correspondentIds, correspondentIds) &&
      listEquals(other.documentTypeIds, documentTypeIds) &&
      listEquals(other.storagePathIds, storagePathIds) &&
      other.created == created &&
      other.added == added &&
      other.libraryId == libraryId;

  @override
  int get hashCode => Object.hash(
    sort,
    text,
    tags,
    Object.hashAll(correspondentIds),
    Object.hashAll(documentTypeIds),
    Object.hashAll(storagePathIds),
    created,
    added,
    libraryId,
  );
}
