import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';

/// Home screen while connected. Offers the entry points the [Capabilities]
/// allow; the features behind them arrive in later phases.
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
            CapabilitiesStateView(
              builder: (context, capabilities) =>
                  _EntryPoints(capabilities: capabilities),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l10n.homeConnectionDetails),
                subtitle: Text(l10n.homeConnectionDetailsSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.connection),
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

/// Chat, upload and Library entry points, gated by the [Capabilities]:
/// unusable ones stay visible but disabled with the reason; Library
/// controls appear only when the Instance has Libraries.
class _EntryPoints extends StatelessWidget {
  const _EntryPoints({required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final caps = capabilities;
    return Column(
      children: [
        _EntryTile(
          icon: Icons.forum_outlined,
          title: l10n.homeArchiveChat,
          access: caps.archiveChat,
          availableText: l10n.homeArchiveChatAvailable,
          unavailableText: switch (caps.archiveChat) {
            Access.disabledOnInstance => l10n.accessChatDisabled,
            _ => l10n.accessChatMissingPermission,
          },
        ),
        _EntryTile(
          icon: Icons.upload_file_outlined,
          title: l10n.homeUpload,
          access: caps.upload,
          availableText: l10n.homeUploadAvailable,
          unavailableText: switch (caps.upload) {
            Access.noWritableLibrary => l10n.accessUploadNoLibrary,
            _ => l10n.accessUploadMissingPermission,
          },
        ),
        if (caps.hasLibraries)
          _EntryTile(
            icon: Icons.folder_copy_outlined,
            title: l10n.homeLibraries,
            access: Access.available,
            availableText: l10n.homeLibrariesCount(caps.libraries.length),
            unavailableText: '',
          ),
      ],
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.icon,
    required this.title,
    required this.access,
    required this.availableText,
    required this.unavailableText,
  });

  final IconData icon;
  final String title;
  final Access access;
  final String availableText;
  final String unavailableText;

  @override
  Widget build(BuildContext context) {
    final available = access.isAvailable;
    return Card(
      child: ListTile(
        enabled: available,
        leading: Icon(available ? icon : Icons.block),
        title: Text(title),
        subtitle: Text(available ? availableText : unavailableText),
        trailing: available ? const Icon(Icons.chevron_right) : null,
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).homeComingLater)),
        ),
      ),
    );
  }
}
