import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../scan/presentation/scan_capture.dart';
import '../../upload/presentation/upload_controller.dart';
import '../../upload/presentation/upload_entry.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';

/// The Overview tab: the user's latest Documents and saved chats, with
/// the upload and scan entries the [Capabilities] allow.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: const _BrandTitle()),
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
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.md,
              vertical: AppSpacingTokens.lg,
            ),
            children: [
              const OverviewSearch(),
              const OverviewGreeting(),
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

/// The logo mark with a large "Paperless-AI" beside it.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppBrandMark(),
        const SizedBox(width: AppSpacingTokens.sm),
        Flexible(
          child: Text(
            AppWordmark.name,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(
              color: context.ink.text,
              fontWeight: AppTypeTokens.emphasis,
            ),
          ),
        ),
      ],
    );
  }
}

/// The upload and scan tiles, gated by the [Capabilities]: unusable ones
/// stay visible but disabled with the reason. A stand-in until the
/// Speed-Dial button takes them over (#52).
class _QuickActions extends ConsumerWidget {
  const _QuickActions({required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final uploadUnavailable = unavailableReasonText(
      l10n,
      capabilities.upload,
      missingPermission: l10n.accessUploadMissingPermission,
    );
    return _BentoGrid(
      tiles: [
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
