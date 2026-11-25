import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Home screen while connected. A placeholder until Documents arrive.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.disconnectConfirmTitle),
        content: Text(l10n.disconnectConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.disconnectButton),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(connectionControllerProvider.notifier).disconnect();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = ref.watch(connectionControllerProvider).value;
    final url = status is Connected ? status.credentials.url.toString() : '';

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
                      Icons.cloud_done_outlined,
                      size: AppSpacingTokens.xxl,
                      color: colors.onPrimaryContainer,
                    ),
                    const SizedBox(height: AppSpacingTokens.md),
                    Text(
                      l10n.homeConnectedTitle,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacingTokens.sm),
                    Text(
                      l10n.homeConnectedTo(url),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacingTokens.lg),
            OutlinedButton.icon(
              onPressed: () => _confirmDisconnect(context, ref),
              icon: const Icon(Icons.link_off),
              label: Text(l10n.disconnectButton),
            ),
            const SizedBox(height: AppSpacingTokens.xl),
            Text(l10n.themeSectionTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacingTokens.sm),
            const ThemeModeSelector(),
          ],
        ),
      ),
    );
  }
}
