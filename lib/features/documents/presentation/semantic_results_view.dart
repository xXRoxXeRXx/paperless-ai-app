import 'package:flutter/material.dart';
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
import '../data/semantic_hit.dart';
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
    final hits = state.value;
    if (hits == null) {
      return AppStateView(
        icon: Icons.auto_awesome_outlined,
        title: l10n.semanticPromptTitle,
        message: l10n.semanticPromptBody,
      );
    }
    if (hits.isEmpty) {
      return AppStateView(
        icon: Icons.search_off,
        title: l10n.searchNoResultsTitle,
        message: l10n.semanticNoResultsBody,
      );
    }
    return ListView.builder(
      itemCount: hits.length,
      itemBuilder: (context, index) => _SemanticHitTile(hit: hits[index]),
    );
  }

  static String _errorText(AppLocalizations l10n, Object? error) =>
      switch (error) {
        // 409: RAG is switched off on the Instance.
        ConflictError() => l10n.semanticDisabled,
        InstanceError() => instanceErrorText(l10n, error),
        _ => l10n.errorUnexpected,
      };
}

class _SemanticHitTile extends ConsumerWidget {
  const _SemanticHitTile({required this.hit});

  final SemanticHit hit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = ref
        .watch(documentThumbnailProvider(hit.documentId))
        .value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final created = hit.created;
    final line = [
      if (created != null) DateFormat.yMMMd(locale).format(created),
      ?hit.correspondent,
    ].join(' · ');
    return AppListItem(
      leading: AppThumbnail(bytes: thumbnail),
      title: hit.title,
      subtitle: line.isEmpty ? null : line,
      below: hit.snippet.isEmpty ? null : SnippetText(hit.snippet),
      onTap: () => context.push(AppRoutes.documentDetail(hit.documentId)),
    );
  }
}
