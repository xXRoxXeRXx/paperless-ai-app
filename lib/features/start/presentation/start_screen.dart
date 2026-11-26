import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../settings/presentation/appearance_sheet.dart';
import '../../settings/presentation/settings_button.dart';

/// First screen while not connected: a focused welcome with the brand,
/// what the app offers and the way into the connect flow. The app bar
/// holds the appearance sheet and Settings.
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
              padding: const EdgeInsets.all(AppSpacingTokens.lg),
              children: [
                const AppCard(tone: AppCardTone.hero, child: _Welcome()),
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

/// What the hero card says before connecting.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppWordmark(size: 48),
        const SizedBox(height: AppSpacingTokens.md),
        AppPill(label: l10n.startUnofficialBadge, icon: Icons.groups_outlined),
        const SizedBox(height: AppSpacingTokens.lg),
        Text(l10n.startWelcome, style: textTheme.displaySmall),
        const SizedBox(height: AppSpacingTokens.sm),
        Text(
          l10n.startIntro,
          style: textTheme.bodyLarge?.copyWith(color: context.ink.muted),
        ),
        const SizedBox(height: AppSpacingTokens.lg),
        Wrap(
          spacing: AppSpacingTokens.sm,
          runSpacing: AppSpacingTokens.sm,
          children: [
            AppPill(
              label: l10n.startHighlightSearch,
              icon: Icons.auto_awesome_outlined,
              tone: AppPillTone.accent,
            ),
            AppPill(
              label: l10n.startHighlightChat,
              icon: Icons.forum_outlined,
              tone: AppPillTone.accent,
            ),
            AppPill(
              label: l10n.startHighlightOwnInstance,
              icon: Icons.dns_outlined,
              tone: AppPillTone.accent,
            ),
          ],
        ),
      ],
    );
  }
}
