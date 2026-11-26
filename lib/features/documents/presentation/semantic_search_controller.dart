import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../data/documents_repository.dart';
import '../data/semantic_match.dart';

/// How the search field searches.
enum SearchMode {
  /// Words in the Documents, with filters and Library (the list).
  keyword,

  /// The meaning of the query (`/api/rag/search`); no filters.
  semantic,
}

/// Whether the semantic search may be offered: it needs the `chat` scope
/// and RAG switched on, exactly what Archive Chat needs.
final semanticSearchAvailableProvider = Provider<bool>(
  (ref) =>
      ref.watch(capabilitiesProvider).value?.archiveChat.isAvailable ?? false,
);

/// The mode the user picked with the toggle. A new connection starts in
/// keyword mode.
class SearchModeController extends Notifier<SearchMode> {
  @override
  SearchMode build() {
    ref.watch(instanceClientProvider);
    return SearchMode.keyword;
  }

  void toggle() => state = state == SearchMode.keyword
      ? SearchMode.semantic
      : SearchMode.keyword;
}

final _searchModeChoiceProvider =
    NotifierProvider<SearchModeController, SearchMode>(
      SearchModeController.new,
    );

/// The mode the search works in: the user's pick, but keyword whenever the
/// Capabilities do not allow the semantic search.
final searchModeProvider = Provider<SearchMode>(
  (ref) => ref.watch(semanticSearchAvailableProvider)
      ? ref.watch(_searchModeChoiceProvider)
      : SearchMode.keyword,
);

/// Switches between keyword and semantic search.
void toggleSearchMode(WidgetRef ref) =>
    ref.read(_searchModeChoiceProvider.notifier).toggle();

/// The text of the semantic search; blank means none yet.
class SemanticQueryController extends Notifier<String> {
  @override
  String build() {
    ref.watch(instanceClientProvider);
    return '';
  }

  void set(String text) => state = text.trim();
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
  final repository = ref.watch(documentsRepositoryProvider);
  if (text.isEmpty || repository == null) return null;
  return repository.semanticSearch(text);
  // Failures are shown with a "try again" action instead.
}, retry: (_, _) => null);
