import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../theme_sample/presentation/appearance_section.dart';

/// First screen while not connected: welcome, entry to the connect flow
/// and the theme choice.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            const AppCard(tone: AppCardTone.primary, child: _Welcome()),
            const SizedBox(height: AppSpacingTokens.lg),
            AppButton(
              label: l10n.startConnectButton,
              icon: Icons.link,
              onPressed: () => context.push(AppRoutes.connect),
            ),
            const SizedBox(height: AppSpacingTokens.xl),
            const AppearanceSection(),
          ],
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
        const Icon(Icons.description_outlined, size: AppSpacingTokens.xxl),
        const SizedBox(height: AppSpacingTokens.md),
        Text(l10n.startWelcome, style: textTheme.displaySmall),
        const SizedBox(height: AppSpacingTokens.sm),
        Text(l10n.startIntro, style: textTheme.bodyLarge),
        const SizedBox(height: AppSpacingTokens.md),
        Chip(label: Text(l10n.startUnofficialBadge)),
      ],
    );
  }
}
