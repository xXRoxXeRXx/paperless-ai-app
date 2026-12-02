import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/semantic_match.dart';
import 'document_row.dart';
import 'recent_searches.dart';
import '../../../core/widgets/app_segmented_list.dart';
import 'semantic_search_controller.dart';

/// The semantic search results, most relevant first, with the prompt,
/// loading, empty and error states. Results open the Document on tap.
/// Before anything is searched, the semantic Recent Searches take the
/// place of the prompt, when there are any.
class SemanticResultsView extends ConsumerWidget {
  const SemanticResultsView({super.key, this.scroll, this.onDocumentTap});

  final ScrollController? scroll;
  final ValueChanged<int>? onDocumentTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(semanticResultsProvider);

    Widget scrollableState(Widget child) => CustomScrollView(
      controller: scroll,
      slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
    );

    if (state.isLoading) return scrollableState(const AppStateView.loading());
    if (state.hasError) {
      return scrollableState(
        AppStateView.error(
          title: l10n.semanticFailed,
          message: _errorText(l10n, state.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(semanticResultsProvider),
        ),
      );
    }
    final matches = state.value;
    final recents = matches == null
        ? ref.watch(searchHistoryProvider(SearchKind.semantic)).value ??
              const <String>[]
        : const <String>[];
    if (recents.isNotEmpty) {
      return ListView(
        controller: scroll,
        padding: listPagePadding,
        children: [
          RecentSearches(
            kind: SearchKind.semantic,
            queries: recents,
            onPick: (query) {
              FocusScope.of(context).unfocus();
              ref.read(semanticQueryProvider.notifier).set(query);
            },
          ),
        ],
      );
    }
    if (matches == null) {
      return scrollableState(
        AppStateView(
          icon: Icons.auto_awesome_outlined,
          title: l10n.semanticPromptTitle,
          message: l10n.semanticPromptBody,
        ),
      );
    }
    if (matches.isEmpty) {
      return scrollableState(
        AppStateView(
          icon: Icons.search_off,
          title: l10n.searchNoResultsTitle,
          message: l10n.semanticNoResultsBody,
        ),
      );
    }
    return ListView.builder(
      controller: scroll,
      padding: listPagePadding,
      itemCount: matches.length,
      itemBuilder: (context, index) => appListSegment(
        index: index,
        count: matches.length,
        child: _SemanticMatchTile(
          match: matches[index],
          onTap: onDocumentTap == null
              ? null
              : () => onDocumentTap!(matches[index].documentId),
        ),
      ),
    );
  }

  static String _errorText(AppLocalizations l10n, Object? error) =>
      switch (error) {
        // 409: RAG is switched off on the Instance.
        ConflictError() => l10n.semanticDisabled,
        _ => errorText(l10n, error),
      };
}

class _SemanticMatchTile extends StatelessWidget {
  const _SemanticMatchTile({required this.match, this.onTap});

  final SemanticMatch match;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DocumentListRow(
    id: match.documentId,
    title: match.title,
    created: match.created,
    correspondent: match.correspondent,
    snippet: match.snippet,
    onTap: onTap,
  );
}
