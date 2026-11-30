import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

/// First screen while not connected: a focused welcome with the brand,
/// what the app offers as a segmented list, and the way into the connect
/// flow.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.readingWidth,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacingTokens.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Welcome(),
                  const SizedBox(height: AppSpacingTokens.lg),
                  AppSegmentedList(
                    children: [
                      AppListItem(
                        leading: const AppListLeading.tonalIcon(
                          Icons.description_outlined,
                          tone: AppIconTone.secondary,
                        ),
                        title: l10n.startHighlightDocuments,
                      ),
                      AppListItem(
                        leading: const AppListLeading.tonalIcon(
                          Icons.document_scanner_outlined,
                          tone: AppIconTone.secondary,
                        ),
                        title: l10n.startHighlightScan,
                      ),
                      AppListItem(
                        leading: const AppListLeading.tonalIcon(
                          Icons.auto_awesome_outlined,
                          tone: AppIconTone.secondary,
                        ),
                        title: l10n.startHighlightSearch,
                      ),
                      AppListItem(
                        leading: const AppListLeading.tonalIcon(
                          Icons.forum_outlined,
                          tone: AppIconTone.secondary,
                        ),
                        title: l10n.startHighlightChat,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacingTokens.lg),
                  AppButton(
                    label: l10n.startConnectButton,
                    icon: Icons.link,
                    onPressed: () => context.push(AppRoutes.connect),
                  ),
                  const SizedBox(height: AppSpacingTokens.lg),
                  const _UnofficialBadge(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The head of the Start screen: the centered brand mark, the welcome and
/// what the app is for.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const AppBrandMark(size: AppSizeTokens.brandMarkLarge),
        const SizedBox(height: AppSpacingTokens.lg),
        Text(
          l10n.startWelcome,
          style: textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        Text(
          l10n.startIntro,
          style: textTheme.bodyLarge?.copyWith(color: muted),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Centered note at the bottom of the Start screen that this is an
/// unofficial community client.
class _UnofficialBadge extends StatelessWidget {
  const _UnofficialBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: AppSizeTokens.iconSmall,
            color: muted,
          ),
          const SizedBox(width: AppSpacingTokens.sm),
          Flexible(
            child: Text(
              l10n.startUnofficialBadge,
              style: theme.textTheme.labelLarge?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );
  }
}
