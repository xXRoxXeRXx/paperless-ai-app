import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_list_controller.dart';

/// The search bar in the Overview's app bar, below the brand. Submitting
/// words searches the Documents with them in the Documents tab and
/// empties the field again; blank input does nothing. No filters or
/// semantic toggle: those live in the Documents tab.
class OverviewSearch extends ConsumerStatefulWidget
    implements PreferredSizeWidget {
  const OverviewSearch({super.key});

  /// The search bar's 56dp and the gap below it.
  @override
  Size get preferredSize =>
      const Size.fromHeight(AppSizeTokens.searchBar + AppSpacingTokens.sm);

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
    searchDocumentsFor(ref, text);
    _text.clear();
    context.go(AppRoutes.documents);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacingTokens.md,
        0,
        AppSpacingTokens.md,
        AppSpacingTokens.sm,
      ),
      child: AppSearchField(
        controller: _text,
        hint: l10n.searchHint,
        clearTooltip: l10n.searchClear,
        onSubmitted: _search,
      ),
    );
  }
}
