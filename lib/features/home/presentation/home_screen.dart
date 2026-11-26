import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../app_lock/presentation/app_lock_section.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../scan/presentation/scan_capture.dart';
import '../../theme_sample/presentation/appearance_section.dart';
import '../../upload/presentation/upload_controller.dart';
import '../../upload/presentation/upload_entry.dart';

/// Home screen while connected. Offers the entry points the [Capabilities]
/// allow; some of the features behind them arrive in later phases.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _confirmDisconnect(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.disconnectConfirmTitle,
      body: l10n.disconnectConfirmBody,
      confirmLabel: l10n.disconnectButton,
    );
    if (confirmed) {
      await ref.read(connectionControllerProvider.notifier).disconnect();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            const AppCard(tone: AppCardTone.primary, child: _Connected()),
            const SizedBox(height: AppSpacingTokens.lg),
            AppCard(
              padded: false,
              child: AppListItem(
                leadingIcon: Icons.description_outlined,
                title: l10n.documentsTitle,
                subtitle: l10n.documentsEntrySubtitle,
                trailingIcon: Icons.chevron_right,
                onTap: () => context.push(AppRoutes.documents),
              ),
            ),
            CapabilitiesStateView(
              builder: (context, capabilities) =>
                  _EntryPoints(capabilities: capabilities),
            ),
            AppCard(
              padded: false,
              child: AppListItem(
                leadingIcon: Icons.info_outline,
                title: l10n.homeConnectionDetails,
                subtitle: l10n.homeConnectionDetailsSubtitle,
                trailingIcon: Icons.chevron_right,
                onTap: () => context.push(AppRoutes.connection),
              ),
            ),
            const SizedBox(height: AppSpacingTokens.lg),
            AppButton(
              label: l10n.disconnectButton,
              icon: Icons.link_off,
              style: AppButtonStyle.outlined,
              onPressed: () => _confirmDisconnect(context, ref),
            ),
            const SizedBox(height: AppSpacingTokens.xl),
            const AppearanceSection(),
            // Until the Settings screen hosts it.
            const SizedBox(height: AppSpacingTokens.xl),
            const AppLockSection(),
          ],
        ),
      ),
    );
  }
}

/// What the hero card says while connected.
class _Connected extends ConsumerWidget {
  const _Connected();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.cloud_done_outlined, size: AppSpacingTokens.xxl),
        const SizedBox(height: AppSpacingTokens.md),
        Text(l10n.homeConnectedTitle, style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacingTokens.sm),
        Text(l10n.homeConnectedTo(url), style: textTheme.bodyLarge),
      ],
    );
  }
}

/// Chat, upload and Library entry points, gated by the [Capabilities]:
/// unusable ones stay visible but disabled with the reason; Library
/// controls appear only when the Instance has Libraries.
class _EntryPoints extends ConsumerWidget {
  const _EntryPoints({required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final caps = capabilities;
    final uploadUnavailable = unavailableReasonText(
      l10n,
      caps.upload,
      missingPermission: l10n.accessUploadMissingPermission,
    );
    return Column(
      children: [
        _EntryTile(
          icon: Icons.forum_outlined,
          title: l10n.homeArchiveChat,
          subtitle: l10n.homeArchiveChatAvailable,
          unavailableReason: unavailableReasonText(
            l10n,
            caps.archiveChat,
            missingPermission: l10n.accessChatMissingPermission,
          ),
          onTap: () => context.push(AppRoutes.archiveChat),
        ),
        // Past chats are on the device, so they open whatever the
        // Capabilities say.
        _EntryTile(
          icon: Icons.history,
          title: l10n.chatHistoryTitle,
          subtitle: l10n.homePastChatsSubtitle,
          onTap: () => context.push(AppRoutes.chatHistory),
        ),
        _EntryTile(
          icon: Icons.upload_file_outlined,
          title: l10n.homeUpload,
          subtitle: _uploadSubtitle(l10n, ref.watch(uploadControllerProvider)),
          unavailableReason: uploadUnavailable,
          onTap: () => ref.read(uploadEntryProvider).open(),
        ),
        // A scan is uploaded: the reason above covers it too.
        _EntryTile(
          icon: Icons.document_scanner_outlined,
          title: l10n.homeScan,
          subtitle: l10n.homeScanAvailable,
          enabled: uploadUnavailable == null,
          onTap: () => startScan(context, ref),
        ),
        if (caps.hasLibraries)
          _EntryTile(
            icon: Icons.folder_copy_outlined,
            title: l10n.homeLibraries,
            subtitle: l10n.homeLibrariesCount(caps.libraries.length),
          ),
      ],
    );
  }
}

/// What the upload entry says: how many uploads are still processing,
/// that earlier uploads ended, or what it is for.
String _uploadSubtitle(AppLocalizations l10n, UploadFormState upload) {
  final processing = upload.items.where((i) => i.processing).length;
  if (processing > 0) return l10n.homeUploadProcessing(processing);
  if (upload.items.isNotEmpty) return l10n.homeUploadFinished;
  return l10n.homeUploadAvailable;
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.unavailableReason,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String title;

  /// Shown while the function is available.
  final String subtitle;

  /// Why the function cannot be used; null when it can.
  final String? unavailableReason;

  /// False disables the function without a reason of its own, when an
  /// entry nearby already gives it.
  final bool enabled;

  /// Opens the function; null while it is not built yet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final available = enabled && unavailableReason == null;
    return AppCard(
      padded: false,
      child: AppListItem(
        enabled: available,
        leadingIcon: available ? icon : Icons.block,
        title: title,
        subtitle: unavailableReason ?? subtitle,
        trailingIcon: available ? Icons.chevron_right : null,
        onTap:
            onTap ??
            () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context).homeComingLater),
              ),
            ),
      ),
    );
  }
}
