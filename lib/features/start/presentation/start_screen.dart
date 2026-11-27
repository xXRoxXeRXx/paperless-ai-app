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
import '../../settings/presentation/appearance_sheet.dart';
import '../../settings/presentation/settings_button.dart';

/// First screen while not connected: a focused welcome with the brand,
/// what the app offers as a segmented list, and the way into the connect
/// flow. The app bar holds the appearance sheet and Settings.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(actions: const [AppearanceButton(), SettingsButton()]),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.readingWidth,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(AppSpacingTokens.md),
              children: [
                const _Welcome(),
                const SizedBox(height: AppSpacingTokens.lg),
                AppSegmentedList(
                  children: [
                    AppListItem(
                      leadingIcon: Icons.auto_awesome_outlined,
                      leadingIconTone: AppIconTone.secondary,
                      title: l10n.startHighlightSearch,
                    ),
                    AppListItem(
                      leadingIcon: Icons.forum_outlined,
                      leadingIconTone: AppIconTone.secondary,
                      title: l10n.startHighlightChat,
                    ),
                    AppListItem(
                      leadingIcon: Icons.dns_outlined,
                      leadingIconTone: AppIconTone.secondary,
                      title: l10n.startHighlightOwnInstance,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacingTokens.lg),
                AppButton(
                  label: l10n.startConnectButton,
                  icon: Icons.link,
                  onPressed: () => context.push(AppRoutes.connect),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The head of the Start screen: the wordmark, the welcome, what the app
/// is for and the note that it is an unofficial client.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppWordmark(size: 48),
        const SizedBox(height: AppSpacingTokens.lg),
        Text(l10n.startWelcome, style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacingTokens.sm),
        Text(
          l10n.startIntro,
          style: textTheme.bodyLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacingTokens.md),
        Row(
          children: [
            Icon(
              Icons.groups_outlined,
              size: AppSizeTokens.iconSmall,
              color: muted,
            ),
            const SizedBox(width: AppSpacingTokens.sm),
            Expanded(
              child: Text(
                l10n.startUnofficialBadge,
                style: textTheme.labelLarge?.copyWith(color: muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
