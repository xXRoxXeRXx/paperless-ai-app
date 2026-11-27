import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../documents/presentation/semantic_search_controller.dart';

/// The search field at the top of the Overview. Submitting words searches
/// the Documents with them in the Documents tab and empties the field
/// again; blank input does nothing. No filters or semantic toggle: those
/// live in the Documents tab.
class OverviewSearch extends ConsumerStatefulWidget {
  const OverviewSearch({super.key});

  @override
  ConsumerState<OverviewSearch> createState() => _OverviewSearchState();
}

class _OverviewSearchState extends ConsumerState<OverviewSearch> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String input) {
    final text = input.trim();
    if (text.isEmpty) return;
    // The words are a keyword search, so the list must show it.
    if (ref.read(searchModeProvider) == SearchMode.semantic) {
      toggleSearchMode(ref);
    }
    ref
        .read(documentQueryProvider.notifier)
        .update((q) => q.copyWith(text: text));
    _text.clear();
    context.go(AppRoutes.documents);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacingTokens.lg),
      child: AppSearchField(
        controller: _text,
        hint: l10n.searchHint,
        clearTooltip: l10n.searchClear,
        onSubmitted: _search,
        onCleared: () {},
      ),
    );
  }
}
