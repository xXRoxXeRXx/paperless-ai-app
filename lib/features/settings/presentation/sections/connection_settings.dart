import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/capabilities/capabilities.dart';
import '../../../../core/connection/connection_controller.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_group.dart';

/// The connected account and Instance as one row that opens its details,
/// followed by signing out. Hidden while disconnected.
class ConnectionSettings extends ConsumerWidget {
  const ConnectionSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(connectedInstanceUrlProvider);
    if (url == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final userName = ref.watch(capabilitiesProvider).value?.userName;
    return SettingsGroup(
      children: [
        AppListItem(
          leading: const AppListLeading.widget(
            UserAvatarCircle(size: AppSizeTokens.tonalIcon),
          ),
          title: userName ?? l10n.connectionInstance,
          subtitle: url,
          monospaceSubtitle: true,
          titleMaxLines: 1,
          subtitleMaxLines: 1,
          trailing: const AppListTrailing.icon(Icons.chevron_right),
          onTap: () => context.push(AppRoutes.instance),
        ),
        const _SignOutRow(),
      ],
    );
  }
}

/// Signing out of the active Account, after a confirmation: wipes its
/// credentials and data from the device and continues with the next
/// Account, or, after the last one, also wipes the local logs and returns
/// to the start screen.
class _SignOutRow extends ConsumerWidget {
  const _SignOutRow();

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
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
    // The next Account on the device continues, if there is one.
    final stillConnected =
        ref.read(connectionControllerProvider).value is Connected;
    router.go(stillConnected ? AppRoutes.home : AppRoutes.start);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AppListItem(
      leading: const AppListLeading.tonalIcon(
        Icons.logout,
        tone: AppIconTone.error,
      ),
      title: l10n.disconnectButton,
      subtitle: l10n.disconnectSubtitle,
      onTap: () => _confirmSignOut(context, ref),
    );
  }
}
