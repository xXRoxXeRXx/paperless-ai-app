import 'dart:ui' show Color;

/// Something `GET /api/metadata` lists: its [id] is only unique within
/// its [libraryId] in the Built-in Archive.
abstract interface class LibraryScoped {
  int get id;
  int? get libraryId;
}

/// A tag, correspondent, document type or storage path.
class MetadataItem implements LibraryScoped {
  const MetadataItem({
    required this.id,
    required this.name,
    this.documentCount,
    this.libraryId,
    this.color,
    this.userCanChange,
    this.childCount = 0,
  });

  @override
  final int id;
  final String name;
  final int? documentCount;

  /// The Library it belongs to in the Built-in Archive. Ids are only
  /// unique within one Library there.
  @override
  final int? libraryId;

  /// Tags only; null when the Instance sent none or not as `#rrggbb`.
  final Color? color;

  /// Whether the user may change or delete it, as Paperless-ngx's object
  /// permissions tell (`user_can_change`). Null when the Instance does not
  /// say, as Paperless-AI, which counts as allowed.
  final bool? userCanChange;

  /// Tags on Paperless-ngx 3.x: how many child tags (at any depth) hang
  /// below it, which deleting it deletes too.
  final int childCount;
}

/// The distinct names of [items], in their order: the same name may stand
/// for items of several Libraries.
List<String> distinctNames(Iterable<MetadataItem> items) => [
  ...{for (final item in items) item.name},
];

/// One option of a `select` Custom Field.
class CustomFieldSelectOption {
  const CustomFieldSelectOption({required this.id, required this.label});

  /// What a Document's value names: the option id, or for the plain-string
  /// options of older Paperless-ngx versions their position as text.
  final String id;
  final String label;
}

/// A Custom Field definition from `GET /api/metadata`: what a Document's
/// Custom Field value means and how it is shown.
class CustomFieldDefinition implements LibraryScoped {
  const CustomFieldDefinition({
    required this.id,
    required this.name,
    required this.dataType,
    this.defaultCurrency,
    this.selectOptions = const [],
    this.libraryId,
  });

  @override
  final int id;
  final String name;

  /// `data_type`, such as `string`, `monetary` or `select`. Kept as text so
  /// types newer than the app still show.
  final String dataType;

  /// `extra_data.default_currency` of `monetary` fields, such as `EUR`.
  final String? defaultCurrency;

  /// `extra_data.select_options` of `select` fields.
  final List<CustomFieldSelectOption> selectOptions;

  /// The Library it belongs to in the Built-in Archive.
  @override
  final int? libraryId;

  /// The label of the `select` option a Document's [value] names; null
  /// when no option has that id.
  String? optionLabel(Object? value) {
    for (final option in selectOptions) {
      if (option.id == '$value') return option.label;
    }
    return null;
  }
}

/// The names behind the ids in Document rows and facets, across every
/// readable Library.
class DocumentMetadata {
  const DocumentMetadata({
    this.tags = const [],
    this.correspondents = const [],
    this.documentTypes = const [],
    this.storagePaths = const [],
    this.customFields = const [],
  });

  static const empty = DocumentMetadata();

  final List<MetadataItem> tags;
  final List<MetadataItem> correspondents;
  final List<MetadataItem> documentTypes;

  /// The storage paths: Paperless-ngx's `/api/storage_paths/` or the
  /// Built-in Archive's `/api/storage-paths`; empty when the Instance
  /// offers none to the user.
  final List<MetadataItem> storagePaths;

  /// The Custom Field definitions, to read a Document's Custom Fields.
  final List<CustomFieldDefinition> customFields;

  /// The options for filtering within [libraryId]: that Library's items
  /// and those of no Library. Null (every Library) keeps them all, so the
  /// same id can then stand for items of several Libraries.
  DocumentMetadata inLibrary(int? libraryId) {
    if (libraryId == null) return this;
    List<T> own<T extends LibraryScoped>(List<T> items) => [
      for (final item in items)
        if (item.libraryId == null || item.libraryId == libraryId) item,
    ];
    return DocumentMetadata(
      tags: own(tags),
      correspondents: own(correspondents),
      documentTypes: own(documentTypes),
      storagePaths: own(storagePaths),
      customFields: own(customFields),
    );
  }

  /// The tag with [id]. Pass the Document's [libraryId] so equal ids from
  /// other Libraries do not match.
  MetadataItem? tag(int id, {int? libraryId}) => _find(tags, id, libraryId);

  String? tagName(int id, {int? libraryId}) =>
      tag(id, libraryId: libraryId)?.name;

  String? correspondentName(int id, {int? libraryId}) =>
      _find(correspondents, id, libraryId)?.name;

  String? documentTypeName(int id, {int? libraryId}) =>
      _find(documentTypes, id, libraryId)?.name;

  String? storagePathName(int id, {int? libraryId}) =>
      _find(storagePaths, id, libraryId)?.name;

  /// The Custom Field definition with [id], preferring the Document's
  /// [libraryId] like [tag].
  CustomFieldDefinition? customField(int id, {int? libraryId}) =>
      _find(customFields, id, libraryId);

  static T? _find<T extends LibraryScoped>(
    List<T> items,
    int id,
    int? library,
  ) {
    T? fallback;
    for (final item in items) {
      if (item.id != id) continue;
      if (library == null || item.libraryId == library) return item;
      if (item.libraryId == null) fallback = item;
    }
    return fallback;
  }
}
