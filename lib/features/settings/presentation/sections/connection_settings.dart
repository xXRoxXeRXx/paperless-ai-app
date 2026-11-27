import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../connection/presentation/instance_details.dart';
import '../settings_section.dart';

/// The connected Instance and its Capabilities (with "check again"), and
/// the way to disconnect. Hidden while disconnected.
class ConnectionSettings extends ConsumerWidget {
  const ConnectionSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (ref.watch(connectedInstanceUrlProvider) == null) {
      return const SizedBox.shrink();
    }
    return SettingsSection(
      title: l10n.settingsInstanceSectionTitle,
      children: const [
        InstanceDetails(),
        SizedBox(height: AppSpacingTokens.md),
        _DisconnectCard(),
      ],
    );
  }
}

/// Disconnecting, after a confirmation: wipes the credentials and the data
/// of the Instance from the device and returns to the start screen.
class _DisconnectCard extends ConsumerWidget {
  const _DisconnectCard();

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
    return AppCard(
      padded: false,
      child: AppListItem(
        leadingIcon: Icons.link_off,
        leadingIconColor: context.ink.danger,
        title: l10n.disconnectButton,
        subtitle: l10n.disconnectSubtitle,
        onTap: () => _confirmDisconnect(context, ref),
      ),
    );
  }
}
