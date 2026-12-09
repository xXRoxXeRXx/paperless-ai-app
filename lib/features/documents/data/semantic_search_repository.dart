import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import 'paperless_ai/paperless_ai_semantic_search_repository.dart';
import 'semantic_match.dart';

/// Finds Documents by meaning rather than by keyword. Paperless-AI only.
abstract interface class SemanticSearchRepository {
  /// Documents whose meaning matches [text], most relevant first. No
  /// pagination and no filters.
  Future<List<SemanticMatch>> semanticSearch(String text);
}

/// The repository for the current connection; null while disconnected.
final semanticSearchRepositoryProvider = Provider<SemanticSearchRepository?>((
  ref,
) {
  final client = ref.watch(instanceClientProvider);
  if (client == null) return null;
  return PaperlessAiSemanticSearchRepository(client);
});
