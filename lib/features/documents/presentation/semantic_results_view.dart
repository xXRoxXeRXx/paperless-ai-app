import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_thumbnail.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/semantic_match.dart';
import 'document_list_controller.dart';
import 'semantic_search_controller.dart';
import 'snippet_text.dart';

/// The semantic search results, most relevant first, with the prompt,
/// loading, empty and error states. Results open the Document on tap.
class SemanticResultsView extends ConsumerWidget {
  const SemanticResultsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(semanticResultsProvider);

    if (state.isLoading) return const AppStateView.loading();
    if (state.hasError) {
      return AppStateView.error(
        title: l10n.semanticFailed,
        message: _errorText(l10n, state.error),
        actionLabel: l10n.documentsTryAgain,
        onAction: () => ref.invalidate(semanticResultsProvider),
      );
    }
    final matches = state.value;
    if (matches == null) {
      return AppStateView(
        icon: Icons.auto_awesome_outlined,
        title: l10n.semanticPromptTitle,
        message: l10n.semanticPromptBody,
      );
    }
    if (matches.isEmpty) {
      return AppStateView(
        icon: Icons.search_off,
        title: l10n.searchNoResultsTitle,
        message: l10n.semanticNoResultsBody,
      );
    }
    return ListView.builder(
      itemCount: matches.length,
      itemBuilder: (context, index) =>
          _SemanticMatchTile(match: matches[index]),
    );
  }

  static String _errorText(AppLocalizations l10n, Object? error) =>
      switch (error) {
        // 409: RAG is switched off on the Instance.
        ConflictError() => l10n.semanticDisabled,
        _ => errorText(l10n, error),
      };
}

class _SemanticMatchTile extends ConsumerWidget {
  const _SemanticMatchTile({required this.match});

  final SemanticMatch match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = ref
        .watch(documentThumbnailProvider(match.documentId))
        .value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final created = match.created;
    final line = [
      if (created != null) DateFormat.yMMMd(locale).format(created),
      ?match.correspondent,
    ].join(' · ');
    return AppListItem(
      leading: AppThumbnail(bytes: thumbnail),
      title: match.title,
      subtitle: line.isEmpty ? null : line,
      below: match.snippet.isEmpty ? null : SnippetText(match.snippet),
      onTap: () => context.push(AppRoutes.documentDetail(match.documentId)),
    );
  }
}
