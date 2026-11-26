import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../scan/presentation/scan_capture.dart';
import '../../upload/presentation/upload_controller.dart';
import '../../upload/presentation/upload_entry.dart';

/// Home screen while connected. Offers the entry points the [Capabilities]
/// allow; some of the features behind them arrive in later phases.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            const AppCard(tone: AppCardTone.hero, child: _Connected()),
            const SizedBox(height: AppSpacingTokens.lg),
            CapabilitiesStateView(
              builder: (context, capabilities) =>
                  _EntryPoints(capabilities: capabilities),
            ),
          ],
        ),
      ),
    );
  }
}

/// The hero status card: the connected Instance URL in Geist Mono, the
/// Paperless-AI version, the archive mode and, when the key has one, the
/// username. Version, mode and username follow once the Capabilities are
/// known.
class _Connected extends ConsumerWidget {
  const _Connected();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final url = ref.watch(connectedInstanceUrlProvider) ?? '';
    final caps = ref.watch(capabilitiesProvider).value;
    final username = caps?.username;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppWordmark(version: caps?.instanceVersion),
        const SizedBox(height: AppSpacingTokens.lg),
        Text(l10n.homeConnectedTitle, style: textTheme.headlineSmall),
        const SizedBox(height: AppSpacingTokens.xs),
        Text(
          url,
          style: textTheme.bodyMedium?.copyWith(
            fontFamily: AppTypeTokens.monospaceFamily,
            color: context.ink.muted,
          ),
        ),
        if (caps != null) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Wrap(
            spacing: AppSpacingTokens.sm,
            runSpacing: AppSpacingTokens.sm,
            children: [
              AppPill(
                icon: Icons.inventory_2_outlined,
                label: archiveModeText(l10n, caps.archiveMode),
                tone: AppPillTone.accent,
              ),
              if (username != null && username.isNotEmpty)
                AppPill(icon: Icons.person_outline, label: username),
            ],
          ),
        ],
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
          onTap: () => context.go(AppRoutes.archiveChat),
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
