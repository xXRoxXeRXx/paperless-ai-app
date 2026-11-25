import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// First screen while not connected: welcome, entry to the connect flow
/// and the theme choice.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            Card(
              color: colors.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacingTokens.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: AppSpacingTokens.xxl,
                      color: colors.onPrimaryContainer,
                    ),
                    const SizedBox(height: AppSpacingTokens.md),
                    Text(
                      l10n.startWelcome,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacingTokens.sm),
                    Text(
                      l10n.startIntro,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacingTokens.md),
                    Chip(label: Text(l10n.startUnofficialBadge)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacingTokens.lg),
            FilledButton.icon(
              onPressed: () => context.push(AppRoutes.connect),
              icon: const Icon(Icons.link),
              label: Text(l10n.startConnectButton),
            ),
            const SizedBox(height: AppSpacingTokens.xl),
            Text(l10n.themeSectionTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacingTokens.sm),
            const ThemeModeSelector(),
            const SizedBox(height: AppSpacingTokens.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.themeSampleOpen,
                icon: Icons.palette_outlined,
                style: AppButtonStyle.text,
                onPressed: () => context.push(AppRoutes.themeSample),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
