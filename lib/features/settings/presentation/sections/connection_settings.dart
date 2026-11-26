import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/capabilities/capabilities_text.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../connection/presentation/capabilities_state_view.dart';
import '../settings_section.dart';

/// The connected Instance, its archive mode, what the API Key may do, and
/// the way to disconnect. Hidden while disconnected.
///
/// The Instance does not tell when a key expires, so no expiry is shown.
class ConnectionSettings extends ConsumerWidget {
  const ConnectionSettings({super.key});

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    // Settings stays reachable without a connection: leave for the start
    // screen ourselves. This section is gone by then, so hold the router.
    final router = GoRouter.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.disconnectConfirmTitle,
      body: l10n.disconnectConfirmBody,
      confirmLabel: l10n.disconnectButton,
    );
    if (!confirmed) return;
    await ref.read(connectionControllerProvider.notifier).disconnect();
    router.go(AppRoutes.start);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final url = ref.watch(connectedInstanceUrlProvider);
    if (url == null) return const SizedBox.shrink();

    return SettingsSection(
      title: l10n.connectionTitle,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              AppListItem(
                leadingIcon: Icons.dns_outlined,
                title: l10n.connectionInstance,
                subtitle: url,
              ),
              CapabilitiesStateView(
                builder: (context, capabilities) =>
                    _KeyDetails(capabilities: capabilities),
              ),
              AppListItem(
                leadingIcon: Icons.info_outline,
                title: l10n.homeConnectionDetails,
                subtitle: l10n.homeConnectionDetailsSubtitle,
                trailingIcon: Icons.chevron_right,
                onTap: () => context.push(AppRoutes.connection),
              ),
            ],
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.disconnectButton,
            icon: Icons.link_off,
            style: AppButtonStyle.text,
            onPressed: () => _confirmDisconnect(context, ref),
          ),
        ),
      ],
    );
  }
}

class _KeyDetails extends StatelessWidget {
  const _KeyDetails({required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        AppListItem(
          leadingIcon: Icons.inventory_2_outlined,
          title: l10n.connectionArchiveMode,
          subtitle: archiveModeText(l10n, capabilities.archiveMode),
        ),
        AppListItem(
          leadingIcon: Icons.key_outlined,
          title: l10n.settingsKeyPermissions,
          subtitle: keyPermissionsText(l10n, capabilities),
        ),
      ],
    );
  }
}
