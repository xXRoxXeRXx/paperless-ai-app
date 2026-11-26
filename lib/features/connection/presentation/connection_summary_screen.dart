import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'capabilities_state_view.dart';

/// Connection summary: the Instance, its archive mode, and what the API Key
/// may do (the [Capabilities]).
class ConnectionSummaryScreen extends ConsumerWidget {
  const ConnectionSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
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
            AppButton(
              label: l10n.capabilitiesCheckAgain,
              icon: Icons.refresh,
              style: AppButtonStyle.outlined,
              onPressed: checking
                  ? null
                  : () => ref.read(capabilitiesProvider.notifier).recheck(),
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
    final caps = capabilities;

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
        AppSectionHeading(l10n.connectionCapabilities),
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
        AppSectionHeading(l10n.homeLibraries),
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
  Widget build(BuildContext context) => AppListItem(
    inset: false,
    leadingIcon: icon,
    title: label,
    subtitle: value,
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
    return AppListItem(
      inset: false,
      leadingIcon: allowed ? Icons.check_circle_outline : Icons.block,
      leadingIconColor: allowed ? colors.primary : colors.error,
      title: label,
      subtitle: accessStatusText(l10n, access),
    );
  }
}
