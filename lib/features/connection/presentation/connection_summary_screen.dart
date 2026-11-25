import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'capabilities_state_view.dart';

/// Connection summary: the Instance, its archive mode, and what the API Key
/// may do (the [Capabilities]).
class ConnectionSummaryScreen extends ConsumerWidget {
  const ConnectionSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(connectionControllerProvider).value;
    final url = status is Connected ? status.credentials.url.toString() : '';
    final checking = ref.watch(capabilitiesProvider).isLoading;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.connectionTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            _Row(label: l10n.connectionInstance, value: url),
            CapabilitiesStateView(
              builder: (context, capabilities) =>
                  _Details(capabilities: capabilities),
            ),
            const SizedBox(height: AppSpacingTokens.lg),
            OutlinedButton.icon(
              onPressed: checking
                  ? null
                  : () => ref.read(capabilitiesProvider.notifier).recheck(),
              icon: const Icon(Icons.refresh),
              label: Text(l10n.capabilitiesCheckAgain),
            ),
          ],
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final caps = capabilities;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(
        top: AppSpacingTokens.lg,
        bottom: AppSpacingTokens.sm,
      ),
      child: Text(text, style: theme.textTheme.titleLarge),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Row(
          label: l10n.connectionArchiveMode,
          value: archiveModeText(l10n, caps.archiveMode),
        ),
        _Row(label: l10n.connectionVersion, value: caps.instanceVersion),
        if (caps.username case final username?)
          _Row(label: l10n.connectionUser, value: username),
        heading(l10n.connectionCapabilities),
        _AccessRow(
          label: l10n.capabilityRead,
          access: caps.canRead ? Access.available : Access.missingPermission,
        ),
        _AccessRow(label: l10n.homeArchiveChat, access: caps.archiveChat),
        _AccessRow(
          label: l10n.capabilityDocumentChat,
          access: caps.documentChat,
        ),
        _AccessRow(label: l10n.homeUpload, access: caps.upload),
        heading(l10n.homeLibraries),
        if (!caps.hasLibraries)
          Text(l10n.connectionNoLibraries)
        else if (caps.libraries.isEmpty)
          Text(l10n.homeLibrariesCount(0))
        else
          for (final library in caps.libraries)
            _Row(
              label: library.name,
              value: libraryRoleText(l10n, library.role),
              icon: Icons.folder_outlined,
            ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.icon});

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: icon == null ? null : Icon(icon),
    title: Text(label),
    subtitle: Text(value),
  );
}

class _AccessRow extends StatelessWidget {
  const _AccessRow({required this.label, required this.access});

  final String label;
  final Access access;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final allowed = access.isAvailable;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        allowed ? Icons.check_circle_outline : Icons.block,
        color: allowed ? colors.primary : colors.error,
      ),
      title: Text(label),
      subtitle: Text(accessStatusText(l10n, access)),
    );
  }
}
