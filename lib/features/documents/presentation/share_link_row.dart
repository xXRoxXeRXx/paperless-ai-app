import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/share_link.dart';

/// Actions offered in the menu of a [ShareLinkRow].
enum ShareLinkAction { copy, share, revoke }

/// Runs copy, share, or confirmed revoke for [link], showing feedback through
/// [ScaffoldMessenger]. Calls [onRevoke] only after the user confirms.
Future<void> handleShareLinkAction(
  BuildContext context,
  WidgetRef ref,
  ShareLink link,
  ShareLinkAction action, {
  required Future<void> Function() onRevoke,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);

  switch (action) {
    case ShareLinkAction.copy:
      await Clipboard.setData(ClipboardData(text: link.url));
      showAppSnackBar(messenger, l10n.shareLinksCopied);
    case ShareLinkAction.share:
      try {
        await ref.read(shareServiceProvider).shareText(link.url);
      } catch (_) {
        showAppSnackBar(messenger, l10n.shareLinksShareFailed);
      }
    case ShareLinkAction.revoke:
      final confirmed = await showAppConfirmDialog(
        context,
        title: l10n.shareLinksRevokeConfirmTitle,
        body: l10n.shareLinksRevokeConfirmBody,
        confirmLabel: l10n.shareLinksRevoke,
        icon: Icons.link_off,
      );
      if (!confirmed || !context.mounted) return;
      await onRevoke();
  }
}

/// One Share Link row: its Document title (in the overview) or URL (in the
/// per-Document sheet), status, original-file marker, downloads, last access
/// and creator, with a menu to copy, share or revoke the link.
class ShareLinkRow extends StatelessWidget {
  const ShareLinkRow({
    super.key,
    required this.link,
    required this.enabled,
    required this.onAction,
    this.showDocumentTitle = false,
    this.onTap,
    this.canRevoke = true,
  });

  final ShareLink link;
  final bool enabled;
  final ValueChanged<ShareLinkAction> onAction;

  /// When true (in the app-wide overview), shows [ShareLink.documentTitle] as
  /// the title and omits the raw URL from the row.
  final bool showDocumentTitle;

  /// Optional tap handler on the row (for example, opening the Document).
  final VoidCallback? onTap;

  /// Whether the menu offers to revoke the link.
  final bool canRevoke;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final format = DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    );
    String day(DateTime time) => format.format(time.toLocal());
    final expiresAt = link.expiresAt;
    final lastAccessAt = link.lastAccessAt;
    final createdBy = link.createdBy;
    final documentTitle = showDocumentTitle ? link.documentTitle : null;
    final status = [
      if (!link.expired)
        expiresAt == null
            ? l10n.shareLinksValidUntilRevoked
            : l10n.shareLinksValidUntil(day(expiresAt)),
      if (link.fileVersion == ShareLinkFileVersion.original)
        l10n.shareLinksFileOriginal,
    ].join(' · ');
    final usage = [
      if (link.downloads case final downloads?)
        l10n.shareLinksDownloads(downloads),
      if (lastAccessAt != null) l10n.shareLinksLastAccess(day(lastAccessAt)),
    ].join(' · ');
    final lines = [
      if (status.isNotEmpty) status,
      if (usage.isNotEmpty) usage,
      if (createdBy != null) l10n.shareLinksCreatedBy(createdBy),
    ];
    final firstLine = lines.isEmpty ? null : lines.first;
    final remainingLines = lines.length > 1
        ? lines.sublist(1)
        : const <String>[];
    final usable = !link.expired;
    return AppListItem(
      leading: AppListLeading.tonalIcon(
        usable ? Icons.link : Icons.link_off,
        tone: usable ? AppIconTone.primary : AppIconTone.secondary,
      ),
      // The expired badge sits in the overline slot, above the title.
      overline: link.expired ? l10n.shareLinksExpired : null,
      title: documentTitle ?? link.url,
      titleMaxLines: 1,
      subtitle: firstLine,
      subtitleMaxLines: 1,
      below: remainingLines.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final line in remainingLines)
                  Text(line, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
      isThreeLine: true,
      onTap: onTap,
      trailing: AppListTrailing.widget(
        AppActionMenuButton<ShareLinkAction>(
          tooltip: l10n.shareLinksActions,
          enabled: enabled,
          options: [
            AppMenuOption(
              value: ShareLinkAction.copy,
              label: l10n.shareLinksCopy,
              icon: Icons.content_copy,
              enabled: usable,
            ),
            AppMenuOption(
              value: ShareLinkAction.share,
              label: l10n.shareLinksShare,
              icon: Icons.share_outlined,
              enabled: usable,
            ),
            if (canRevoke)
              AppMenuOption(
                value: ShareLinkAction.revoke,
                label: l10n.shareLinksRevoke,
                icon: Icons.link_off,
              ),
          ],
          onSelected: onAction,
        ),
      ),
    );
  }
}
