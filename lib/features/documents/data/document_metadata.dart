import 'dart:ui' show Color;

/// A tag, correspondent or document type from `GET /api/metadata`.
class MetadataItem {
  const MetadataItem({
    required this.id,
    required this.name,
    this.documentCount,
    this.libraryId,
    this.color,
  });

  final int id;
  final String name;
  final int? documentCount;

  /// The Library it belongs to in the Built-in Archive. Ids are only
  /// unique within one Library there.
  final int? libraryId;

  /// Tags only; null when the Instance sent none or not as `#rrggbb`.
  final Color? color;

  static MetadataItem? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! int || name is! String) return null;
    final count = json['document_count'];
    final library = json['library_id'];
    final color = json['color'];
    return MetadataItem(
      id: id,
      name: name,
      documentCount: count is int ? count : null,
      libraryId: library is int ? library : null,
      color: _parseColor(color),
    );
  }
}

/// The distinct names of [items], in their order: the same name may stand
/// for items of several Libraries.
List<String> distinctNames(Iterable<MetadataItem> items) => [
  ...{for (final item in items) item.name},
];

/// A CSS colour such as `#a6cee3`, fully opaque; null for anything else.
Color? _parseColor(Object? css) {
  final hex = RegExp(r'^#([0-9a-fA-F]{6})$')
      .firstMatch(css is String ? css : '');
  if (hex == null) return null;
  return Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16));
}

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
class CustomFieldDefinition {
  const CustomFieldDefinition({
    required this.id,
    required this.name,
    required this.dataType,
    this.defaultCurrency,
    this.selectOptions = const [],
    this.libraryId,
  });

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
  final int? libraryId;

  static CustomFieldDefinition? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final type = json['data_type'];
    if (id is! int || name is! String || type is! String) return null;
    final extra = json['extra_data'];
    final currency = extra is Map ? extra['default_currency'] : null;
    final options = extra is Map ? extra['select_options'] : null;
    final library = json['library_id'];
    return CustomFieldDefinition(
      id: id,
      name: name,
      dataType: type,
      defaultCurrency: currency is String && currency.isNotEmpty
          ? currency
          : null,
      selectOptions: [
        if (options is List)
          for (final (index, option) in options.indexed)
            if (option is String)
              CustomFieldSelectOption(id: '$index', label: option)
            else if (option is Map && option['label'] is String)
              CustomFieldSelectOption(
                id: '${option['id'] ?? index}',
                label: option['label'] as String,
              ),
      ],
      libraryId: library is int ? library : null,
    );
  }
}

/// The names behind the ids in Document rows and facets, across every
/// readable Library.
class DocumentMetadata {
  const DocumentMetadata({
    this.tags = const [],
    this.correspondents = const [],
    this.documentTypes = const [],
    this.customFields = const [],
  });

  static const empty = DocumentMetadata();

  final List<MetadataItem> tags;
  final List<MetadataItem> correspondents;
  final List<MetadataItem> documentTypes;

  /// The Custom Field definitions, to read a Document's Custom Fields.
  final List<CustomFieldDefinition> customFields;

  static DocumentMetadata parse(Object? json) {
    List<MetadataItem> items(String key) {
      final list = json is Map ? json[key] : null;
      return [
        if (list is List)
          for (final item in list) ?MetadataItem.tryParse(item),
      ];
    }

    return DocumentMetadata(
      tags: items('tags'),
      correspondents: items('correspondents'),
      documentTypes: items('documentTypes'),
      customFields: [
        if (json is Map && json['customFields'] is List)
          for (final item in json['customFields'] as List)
            ?CustomFieldDefinition.tryParse(item),
      ],
    );
  }

  /// The options for filtering within [libraryId]: that Library's items
  /// and those of no Library. Null (every Library) keeps them all, so the
  /// same id can then stand for items of several Libraries.
  DocumentMetadata inLibrary(int? libraryId) {
    if (libraryId == null) return this;
    List<MetadataItem> own(List<MetadataItem> items) => [
      for (final item in items)
        if (item.libraryId == null || item.libraryId == libraryId) item,
    ];
    return DocumentMetadata(
      tags: own(tags),
      correspondents: own(correspondents),
      documentTypes: own(documentTypes),
      customFields: [
        for (final field in customFields)
          if (field.libraryId == null || field.libraryId == libraryId) field,
      ],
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

  /// The Custom Field definition with [id], preferring the Document's
  /// [libraryId] like [tag].
  CustomFieldDefinition? customField(int id, {int? libraryId}) {
    CustomFieldDefinition? fallback;
    for (final field in customFields) {
      if (field.id != id) continue;
      if (libraryId == null || field.libraryId == libraryId) return field;
      if (field.libraryId == null) fallback = field;
    }
    return fallback;
  }

  static MetadataItem? _find(List<MetadataItem> items, int id, int? library) {
    MetadataItem? fallback;
    for (final item in items) {
      if (item.id != id) continue;
      if (library == null || item.libraryId == library) return item;
      if (item.libraryId == null) fallback = item;
    }
    return fallback;
  }
}
