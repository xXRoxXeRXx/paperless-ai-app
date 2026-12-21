import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/search_history/search_history_controller.dart';
import '../data/semantic_search_repository.dart';
import '../data/semantic_match.dart';

/// Whether the semantic search may be offered: it needs the `chat` scope
/// and RAG switched on, exactly what Archive Chat needs. Paperless-AI only.
final semanticSearchAvailableProvider = Provider<bool>((ref) {
  final caps = ref.watch(capabilitiesProvider).current;
  return caps != null &&
      caps.instanceType.hasSemanticSearch &&
      caps.archiveChat.isAvailable;
});

/// The text of the semantic search; blank means none yet.
class SemanticQueryController extends Notifier<String> {
  @override
  String build() {
    ref.watch(connectedCredentialsProvider);
    return '';
  }

  /// Searches [text], which becomes the newest semantic Recent Search;
  /// blank text clears the search.
  void set(String text) {
    state = text.trim();
    unawaited(
      ref
          .read(searchHistoryProvider(SearchKind.semantic).notifier)
          .record(text),
    );
  }
}

final semanticQueryProvider = NotifierProvider<SemanticQueryController, String>(
  SemanticQueryController.new,
);

/// The semantic search results for [semanticQueryProvider], most relevant
/// first; null before anything was searched.
final semanticResultsProvider = FutureProvider<List<SemanticMatch>?>((
  ref,
) async {
  final text = ref.watch(semanticQueryProvider);
  final repository = ref.watch(semanticSearchRepositoryProvider);
  if (text.isEmpty || repository == null) return null;
  return repository.semanticSearch(text);
  // Failures are shown with a "try again" action instead.
}, retry: (_, _) => null);
