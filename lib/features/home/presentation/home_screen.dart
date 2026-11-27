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
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../scan/presentation/scan_capture.dart';
import '../../upload/presentation/upload_controller.dart';
import '../../upload/presentation/upload_entry.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';

/// The Overview tab: a Bento dashboard with the connection hero, the
/// quick actions the [Capabilities] allow, and previews of the latest
/// Documents and saved chats.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: SafeArea(
        child: AppRefresh(
          // Saved chats update by themselves; Documents may have been
          // added elsewhere.
          onRefresh: () async {
            ref.invalidate(recentDocumentsProvider);
            await ref
                .read(recentDocumentsProvider.future)
                .then<void>((_) {}, onError: (_) {});
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacingTokens.lg),
            children: [
              const AppCard(tone: AppCardTone.hero, child: _Connected()),
              AppSectionHeading(l10n.homeQuickActions),
              CapabilitiesStateView(
                builder: (context, capabilities) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _QuickActions(capabilities: capabilities),
                    if (capabilities.canRead) const RecentDocuments(),
                  ],
                ),
              ),
              const RecentChats(),
            ],
          ),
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

/// The quick-action Bento tiles, gated by the [Capabilities]: unusable
/// ones stay visible but disabled with the reason; the Libraries summary
/// appears only when the Instance has Libraries (Built-in Archive).
class _QuickActions extends ConsumerWidget {
  const _QuickActions({required this.capabilities});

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
    return _BentoGrid(
      tiles: [
        _BentoTile(
          icon: Icons.description_outlined,
          title: l10n.homeBrowseDocuments,
          subtitle: l10n.documentsEntrySubtitle,
          unavailableReason: caps.canRead
              ? null
              : l10n.accessReadMissingPermission,
          onTap: () => context.go(AppRoutes.documents),
        ),
        _BentoTile(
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
        _BentoTile(
          icon: Icons.history,
          title: l10n.chatHistoryTitle,
          subtitle: l10n.homePastChatsSubtitle,
          onTap: () => context.push(AppRoutes.chatHistory),
        ),
        _BentoTile(
          icon: Icons.upload_file_outlined,
          title: l10n.homeUpload,
          subtitle: _uploadSubtitle(l10n, ref.watch(uploadControllerProvider)),
          unavailableReason: uploadUnavailable,
          onTap: () => ref.read(uploadEntryProvider).open(),
        ),
        // A scan is uploaded: the reason above covers it too.
        _BentoTile(
          icon: Icons.document_scanner_outlined,
          title: l10n.homeScan,
          subtitle: l10n.homeScanAvailable,
          enabled: uploadUnavailable == null,
          onTap: () => startScan(context, ref),
        ),
        // A summary only: the app has no Library browser.
        if (caps.hasLibraries)
          _BentoTile(
            icon: Icons.folder_copy_outlined,
            title: l10n.homeLibraries,
            subtitle: l10n.homeLibrariesCount(caps.libraries.length),
          ),
      ],
    );
  }
}

/// What the upload tile says: how many uploads are still processing,
/// that earlier uploads ended, or what it is for.
String _uploadSubtitle(AppLocalizations l10n, UploadFormState upload) {
  final processing = upload.items.where((i) => i.processing).length;
  if (processing > 0) return l10n.homeUploadProcessing(processing);
  if (upload.items.isNotEmpty) return l10n.homeUploadFinished;
  return l10n.homeUploadAvailable;
}

/// Lays [tiles] out two by two, each pair as tall as its taller tile; an
/// odd last tile spans the full width.
class _BentoGrid extends StatelessWidget {
  const _BentoGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    const gap = AppSpacingTokens.sm;
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tiles[i]),
                  if (i + 1 < tiles.length) ...[
                    const SizedBox(width: gap),
                    Expanded(child: tiles[i + 1]),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One quick action: an accent icon badge, its name, and what it does or
/// why it cannot be used.
class _BentoTile extends StatelessWidget {
  const _BentoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.unavailableReason,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String title;

  /// Shown while the action is available.
  final String subtitle;

  /// Why the action cannot be used; null when it can.
  final String? unavailableReason;

  /// False disables the action without a reason of its own, when a tile
  /// nearby already gives it.
  final bool enabled;

  /// Runs the action; null for a tile that only summarises.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final available = enabled && unavailableReason == null;
    final ink = context.ink;
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      enabled: available,
      child: AppCard(
        onTap: available ? onTap : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: available ? ink.accentSoft : ink.surface2,
                borderRadius: AppRadii.medium,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacingTokens.sm),
                child: Icon(
                  available ? icon : Icons.block,
                  color: available ? ink.accentText : ink.muted,
                ),
              ),
            ),
            const SizedBox(height: AppSpacingTokens.md),
            Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: AppTypeTokens.emphasis,
                color: available ? ink.text : ink.muted,
              ),
            ),
            const SizedBox(height: AppSpacingTokens.xxs),
            Text(
              unavailableReason ?? subtitle,
              style: textTheme.bodySmall?.copyWith(color: ink.muted),
            ),
          ],
        ),
      ),
    );
  }
}
