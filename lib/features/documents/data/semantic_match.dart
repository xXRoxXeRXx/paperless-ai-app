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
}
