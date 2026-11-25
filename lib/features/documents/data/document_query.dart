import 'package:flutter/foundation.dart';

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

const Object _unset = Object();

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
    this.tagsAny = const [],
    this.tagsAll = const [],
    this.tagsNone = const [],
    this.correspondentIds = const [],
    this.documentTypeIds = const [],
    this.createdFrom,
    this.createdTo,
    this.addedFrom,
    this.addedTo,
    this.libraryId,
  });

  final DocumentSort sort;

  /// Keyword search; blank means none.
  final String text;

  /// Documents with any of these tags.
  final List<int> tagsAny;

  /// Documents with all of these tags.
  final List<int> tagsAll;

  /// Documents with none of these tags.
  final List<int> tagsNone;

  /// Documents from one of these correspondents.
  final List<int> correspondentIds;

  /// Documents of one of these types.
  final List<int> documentTypeIds;

  /// Inclusive day ranges; only the date part counts.
  final DateTime? createdFrom;
  final DateTime? createdTo;
  final DateTime? addedFrom;
  final DateTime? addedTo;

  /// One Library; null means every readable Library.
  final int? libraryId;

  /// A copy with the given fields replaced. Pass null to clear a date or
  /// the Library.
  DocumentQuery copyWith({
    DocumentSort? sort,
    String? text,
    List<int>? tagsAny,
    List<int>? tagsAll,
    List<int>? tagsNone,
    List<int>? correspondentIds,
    List<int>? documentTypeIds,
    Object? createdFrom = _unset,
    Object? createdTo = _unset,
    Object? addedFrom = _unset,
    Object? addedTo = _unset,
    Object? libraryId = _unset,
  }) => DocumentQuery(
    sort: sort ?? this.sort,
    text: text ?? this.text,
    tagsAny: tagsAny ?? this.tagsAny,
    tagsAll: tagsAll ?? this.tagsAll,
    tagsNone: tagsNone ?? this.tagsNone,
    correspondentIds: correspondentIds ?? this.correspondentIds,
    documentTypeIds: documentTypeIds ?? this.documentTypeIds,
    createdFrom: identical(createdFrom, _unset)
        ? this.createdFrom
        : createdFrom as DateTime?,
    createdTo: identical(createdTo, _unset)
        ? this.createdTo
        : createdTo as DateTime?,
    addedFrom: identical(addedFrom, _unset)
        ? this.addedFrom
        : addedFrom as DateTime?,
    addedTo: identical(addedTo, _unset) ? this.addedTo : addedTo as DateTime?,
    libraryId: identical(libraryId, _unset)
        ? this.libraryId
        : libraryId as int?,
  );

  /// The query limited to Library [id] (null: every readable Library).
  /// Tag, correspondent and document type ids are namespaced per Library,
  /// so a change of Library drops those filters: the same id would mean
  /// another item there.
  DocumentQuery inLibrary(int? id) => id == libraryId
      ? this
      : copyWith(
          libraryId: id,
          tagsAny: const [],
          tagsAll: const [],
          tagsNone: const [],
          correspondentIds: const [],
          documentTypeIds: const [],
        );

  /// The parameters for `GET /api/documents` (and its facets), leaving out
  /// empty ones. Paging parameters are added by the caller.
  Map<String, String> toQueryParameters() {
    String ids(List<int> values) => values.join(',');
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final trimmed = text.trim();
    return {
      'sort': sort.param,
      if (trimmed.isNotEmpty) 'q': trimmed,
      if (tagsAny.isNotEmpty) 'tags': ids(tagsAny),
      if (tagsAll.isNotEmpty) 'tagsAll': ids(tagsAll),
      if (tagsNone.isNotEmpty) 'tagsNone': ids(tagsNone),
      if (correspondentIds.isNotEmpty) 'correspondent': ids(correspondentIds),
      if (documentTypeIds.isNotEmpty) 'documentType': ids(documentTypeIds),
      if (createdFrom != null) 'createdFrom': day(createdFrom!),
      if (createdTo != null) 'createdTo': day(createdTo!),
      if (addedFrom != null) 'addedFrom': day(addedFrom!),
      if (addedTo != null) 'addedTo': day(addedTo!),
      if (libraryId != null) 'library': '$libraryId',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is DocumentQuery &&
      other.sort == sort &&
      other.text == text &&
      listEquals(other.tagsAny, tagsAny) &&
      listEquals(other.tagsAll, tagsAll) &&
      listEquals(other.tagsNone, tagsNone) &&
      listEquals(other.correspondentIds, correspondentIds) &&
      listEquals(other.documentTypeIds, documentTypeIds) &&
      other.createdFrom == createdFrom &&
      other.createdTo == createdTo &&
      other.addedFrom == addedFrom &&
      other.addedTo == addedTo &&
      other.libraryId == libraryId;

  @override
  int get hashCode => Object.hash(
    sort,
    text,
    Object.hashAll(tagsAny),
    Object.hashAll(tagsAll),
    Object.hashAll(tagsNone),
    Object.hashAll(correspondentIds),
    Object.hashAll(documentTypeIds),
    createdFrom,
    createdTo,
    addedFrom,
    addedTo,
    libraryId,
  );
}
