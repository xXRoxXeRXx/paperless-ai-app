import 'package:flutter/foundation.dart';

import '../../../core/unset.dart';

/// [ids] with [id] added (when [picked]) or removed; the others keep their
/// order.
List<int> toggleId(List<int> ids, int id, {required bool picked}) => [
  for (final other in ids)
    if (other != id) other,
  if (picked) id,
];

/// What the Document list can be sorted by.
enum DocumentSortField {
  created('created'),
  added('added'),
  title('title');

  const DocumentSortField(this.param);

  /// The Instance's name for it in `sort`.
  final String param;
}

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

  /// The value of the `sort` parameter, for example `-created`.
  String get param => descending ? '-${field.param}' : field.param;

  @override
  bool operator ==(Object other) =>
      other is DocumentSort &&
      other.field == field &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(field, descending);
}

/// How the picked tags narrow the list.
enum TagMatch {
  /// Documents with at least one of them (`tags`).
  any('tags'),

  /// Documents with every one of them (`tagsAll`).
  all('tagsAll'),

  /// Documents with none of them (`tagsNone`).
  none('tagsNone');

  const TagMatch(this.param);

  /// The Instance's parameter for tags matched this way.
  final String param;
}

/// The tag filter: the picked tag ids and how they match. One match for
/// all of them; the filter sheet picks tags with [TagMatch.any].
@immutable
class TagFilter {
  const TagFilter(this.ids, {this.match = TagMatch.any});

  /// No tag picked.
  static const empty = TagFilter([]);

  final List<int> ids;
  final TagMatch match;

  bool get isEmpty => ids.isEmpty;

  /// The filter with tag [id] picked or not; [empty] once no tag is left.
  TagFilter toggled(int id, {required bool picked}) {
    final rest = toggleId(ids, id, picked: picked);
    return rest.isEmpty ? empty : TagFilter(rest, match: match);
  }

  /// The same tags matched by [match].
  TagFilter matching(TagMatch match) => TagFilter(ids, match: match);

  @override
  bool operator ==(Object other) =>
      other is TagFilter && other.match == match && listEquals(other.ids, ids);

  @override
  int get hashCode => Object.hash(match, Object.hashAll(ids));
}

/// An inclusive range of days; either end may be open. Only the date part
/// counts.
@immutable
class DayRange {
  const DayRange({this.from, this.to});

  /// Any day.
  static const any = DayRange();

  final DateTime? from;
  final DateTime? to;

  bool get isAny => from == null && to == null;

  /// `YYYY-MM-DD`, as the Instance expects days.
  static String format(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is DayRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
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
    DayRange? created,
    DayRange? added,
    Object? libraryId = unset,
  }) => DocumentQuery(
    sort: sort ?? this.sort,
    text: text ?? this.text,
    tags: tags ?? this.tags,
    correspondentIds: correspondentIds ?? this.correspondentIds,
    documentTypeIds: documentTypeIds ?? this.documentTypeIds,
    created: created ?? this.created,
    added: added ?? this.added,
    libraryId: identical(libraryId, unset) ? this.libraryId : libraryId as int?,
  );

  /// The query limited to Library [id] (null: every readable Library).
  /// Tag, correspondent and document type ids are namespaced per Library,
  /// so a change of Library drops those filters: the same id would mean
  /// another item there.
  DocumentQuery inLibrary(int? id) => id == libraryId
      ? this
      : copyWith(
          libraryId: id,
          tags: TagFilter.empty,
          correspondentIds: const [],
          documentTypeIds: const [],
        );

  /// The parameters for `GET /api/documents` (and its facets), leaving out
  /// empty ones. Paging parameters are added by the caller.
  Map<String, String> toQueryParameters() {
    String ids(List<int> values) => values.join(',');
    final trimmed = text.trim();
    return {
      'sort': sort.param,
      if (trimmed.isNotEmpty) 'q': trimmed,
      if (!tags.isEmpty) tags.match.param: ids(tags.ids),
      if (correspondentIds.isNotEmpty) 'correspondent': ids(correspondentIds),
      if (documentTypeIds.isNotEmpty) 'documentType': ids(documentTypeIds),
      if (created.from case final from?) 'createdFrom': DayRange.format(from),
      if (created.to case final to?) 'createdTo': DayRange.format(to),
      if (added.from case final from?) 'addedFrom': DayRange.format(from),
      if (added.to case final to?) 'addedTo': DayRange.format(to),
      if (libraryId != null) 'library': '$libraryId',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is DocumentQuery &&
      other.sort == sort &&
      other.text == text &&
      other.tags == tags &&
      listEquals(other.correspondentIds, correspondentIds) &&
      listEquals(other.documentTypeIds, documentTypeIds) &&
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
    created,
    added,
    libraryId,
  );
}
