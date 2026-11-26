/// How many Documents of the current query carry each tag, correspondent
/// and document type, from `GET /api/documents/facets`. Only ids and
/// counts; the names come from the metadata.
class DocumentFacets {
  const DocumentFacets({
    this.tags = const {},
    this.correspondents = const {},
    this.documentTypes = const {},
    this.total,
    this.approximate = false,
  });

  final Map<int, int> tags;
  final Map<int, int> correspondents;
  final Map<int, int> documentTypes;

  /// Documents the query matches, when the Instance says.
  final int? total;

  /// True when the Instance counted roughly (Companion Mode over a size).
  final bool approximate;

  /// Null when the Instance gave no count for the tag.
  int? tagCount(int id) => tags[id];

  int? correspondentCount(int id) => correspondents[id];

  int? documentTypeCount(int id) => documentTypes[id];

  static DocumentFacets parse(Object? json) {
    Map<int, int> counts(String key) {
      final list = json is Map ? json[key] : null;
      return {
        if (list is List)
          for (final item in list)
            if (item is Map && item['id'] is int && item['count'] is int)
              item['id'] as int: item['count'] as int,
      };
    }

    final total = json is Map ? json['total'] : null;
    return DocumentFacets(
      tags: counts('tags'),
      correspondents: counts('correspondents'),
      documentTypes: counts('documentTypes'),
      total: total is int ? total : null,
      approximate: json is Map && json['approximate'] == true,
    );
  }
}
