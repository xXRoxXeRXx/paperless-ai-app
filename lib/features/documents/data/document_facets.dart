/// How many Documents of the current query carry each tag, correspondent
/// and document type. Only ids and counts; the names come from the
/// metadata.
class DocumentFacets {
  const DocumentFacets({
    this.tags = const {},
    this.correspondents = const {},
    this.documentTypes = const {},
    this.total,
    this.approximate = false,
    bool? totalApproximate,
  }) : totalApproximate = totalApproximate ?? approximate;

  final Map<int, int> tags;
  final Map<int, int> correspondents;
  final Map<int, int> documentTypes;

  /// Documents the query matches, when the Instance says.
  final int? total;

  /// True when the counts are rough: Companion Mode over a size, or a
  /// filtered query on Paperless-ngx, which only has global counts.
  final bool approximate;

  /// True when [total] is rough; by default as [approximate].
  final bool totalApproximate;

  /// Null when the Instance gave no count for the tag.
  int? tagCount(int id) => tags[id];

  int? correspondentCount(int id) => correspondents[id];

  int? documentTypeCount(int id) => documentTypes[id];
}
