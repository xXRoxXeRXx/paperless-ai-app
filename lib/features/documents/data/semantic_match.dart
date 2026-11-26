/// One result of the semantic search (`POST /api/rag/search`, a
/// `RagSource`): a passage of a Document that matches the meaning of the
/// query. Correspondent and type arrive as names, not ids.
class SemanticMatch {
  const SemanticMatch({
    required this.documentId,
    required this.title,
    this.snippet = '',
    this.correspondent,
    this.created,
  });

  final int documentId;
  final String title;

  /// The matching passage. Treat it as plain text; it may carry `<mark>`
  /// highlights but is never rendered as HTML.
  final String snippet;
  final String? correspondent;
  final DateTime? created;

  /// Parses one source; null when [json] has no document id.
  static SemanticMatch? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['documentId'];
    if (id is! int) return null;
    final title = json['title'];
    final snippet = json['snippet'];
    final correspondent = json['correspondent'];
    final created = json['created'];
    return SemanticMatch(
      documentId: id,
      title: title is String ? title : '',
      snippet: snippet is String ? snippet : '',
      correspondent: correspondent is String ? correspondent : null,
      created: created is String ? DateTime.tryParse(created) : null,
    );
  }

  /// The sources of a search response, in the Instance's order (most
  /// relevant first).
  static List<SemanticMatch> parseList(Object? json) {
    final sources = json is Map ? json['sources'] : null;
    return [
      if (sources is List)
        for (final source in sources) ?tryParse(source),
    ];
  }
}
