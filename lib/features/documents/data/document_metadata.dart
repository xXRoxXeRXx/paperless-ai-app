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

/// The names behind the ids in Document rows and facets, across every
/// readable Library.
class DocumentMetadata {
  const DocumentMetadata({
    this.tags = const [],
    this.correspondents = const [],
    this.documentTypes = const [],
  });

  static const empty = DocumentMetadata();

  final List<MetadataItem> tags;
  final List<MetadataItem> correspondents;
  final List<MetadataItem> documentTypes;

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
