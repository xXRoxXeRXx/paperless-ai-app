import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_group.dart';

/// The connected Instance as one row that opens its details, and the way
/// to disconnect. Hidden while disconnected.
class ConnectionSettings extends ConsumerWidget {
  const ConnectionSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(connectedInstanceUrlProvider);
    if (url == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final username = ref.watch(capabilitiesProvider).value?.username;
    return SettingsGroup(
      children: [
        AppListItem(
          leadingIcon: Icons.dns_outlined,
          leadingIconTone: AppIconTone.secondary,
          title: l10n.connectionInstance,
          subtitle: url,
          monospaceSubtitle: true,
          below: username == null ? null : Text(username),
          trailingIcon: Icons.chevron_right,
          onTap: () => context.push(AppRoutes.instance),
        ),
        const _DisconnectRow(),
      ],
    );
  }
}

/// Disconnecting, after a confirmation: wipes the credentials and the data
/// of the Instance from the device and returns to the start screen.
class _DisconnectRow extends ConsumerWidget {
  const _DisconnectRow();

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    // Settings stays reachable without a connection: leave for the start
    // screen ourselves. This group is gone by then, so hold the router.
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
    return AppListItem(
      leadingIcon: Icons.link_off,
      leadingIconTone: AppIconTone.error,
      title: l10n.disconnectButton,
      subtitle: l10n.disconnectSubtitle,
      onTap: () => _confirmDisconnect(context, ref),
    );
  }
}
