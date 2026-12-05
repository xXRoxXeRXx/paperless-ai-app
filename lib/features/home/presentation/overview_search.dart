import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../shell/presentation/app_shell.dart';

/// The search bar row in the Overview's app bar: the navigation menu button
/// outside its leading edge, a centred search pill in the middle, and the user
/// avatar button outside its trailing edge (opening Accounts). Submitting words
/// searches the Documents with them in the Documents tab and empties the field
/// again; blank input does nothing. No filters or semantic toggle: those live
/// in the Documents tab.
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
    searchDocumentsFor(ref, text);
    _text.clear();
    context.go(AppRoutes.documents);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final openMenu = AppShellMenu.maybeOpen(context);
    return Row(
      children: [
        if (openMenu != null) ...[
          const AppShellMenuButton(),
          const SizedBox(width: AppSpacingTokens.xs),
        ],
        Expanded(
          child: AppSearchField(
            controller: _text,
            hint: l10n.searchHint,
            clearTooltip: l10n.searchClear,
            onSubmitted: _search,
            // The search field of a Material 3 search app bar.
            backgroundColor: Theme.of(context).colorScheme.itemSurface,
            showLeadingIcon: false,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(width: AppSpacingTokens.xs),
        AppIconButton.widget(
          tooltip: l10n.accountsTitle,
          onPressed: () => context.push(AppRoutes.accounts),
          icon: const ExcludeSemantics(child: UserAvatarCircle()),
        ),
      ],
    );
  }
}
