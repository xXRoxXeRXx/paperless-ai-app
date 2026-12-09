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
}
