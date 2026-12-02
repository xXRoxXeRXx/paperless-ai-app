import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/share_link.dart';
import 'document_detail_controller.dart';
import 'share_links_controller.dart';

enum _LinkAction { copy, share, revoke }

/// The content of the Share links sheet of one Document: the options for
/// a new Share Link (how long it works and, when the Document has an
/// archived PDF, which file it hands out) with Create link pinned below,
/// and the existing links with their status, downloads and creator, each
/// with copy, share and revoke in a menu.
class ShareLinksSheet extends ConsumerStatefulWidget {
  const ShareLinksSheet({super.key, required this.documentId, this.scroll});

  final int documentId;

  /// The sheet's scroll controller, so dragging the rows also drags the
  /// sheet.
  final ScrollController? scroll;

  @override
  ConsumerState<ShareLinksSheet> createState() => _ShareLinksSheetState();
}

class _ShareLinksSheetState extends ConsumerState<ShareLinksSheet> {
  var _expiry = ShareLinkExpiry.sevenDays;
  var _fileVersion = ShareLinkFileVersion.archive;

  /// A create or revoke request is running.
  var _busy = false;

  ShareLinksController get _controller =>
      ref.read(shareLinksProvider(widget.documentId).notifier);

  void _show(ScaffoldMessengerState messenger, String message) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String done,
    required String Function(String reason) failed,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      _show(messenger, done);
    } catch (error) {
      _show(messenger, failed(errorText(l10n, error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create(bool hasArchive) {
    final l10n = AppLocalizations.of(context);
    return _run(
      () => _controller.create(
        expiry: _expiry,
        fileVersion: hasArchive ? _fileVersion : ShareLinkFileVersion.archive,
      ),
      done: l10n.shareLinksCreated,
      failed: l10n.shareLinksCreateFailed,
    );
  }

  Future<void> _onLinkAction(ShareLink link, _LinkAction action) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _LinkAction.copy:
        await Clipboard.setData(ClipboardData(text: link.url));
        _show(messenger, l10n.shareLinksCopied);
      case _LinkAction.share:
        try {
          await ref.read(shareServiceProvider).shareText(link.url);
        } catch (_) {
          _show(messenger, l10n.shareLinksShareFailed);
        }
      case _LinkAction.revoke:
        final confirmed = await showAppConfirmDialog(
          context,
          title: l10n.shareLinksRevokeConfirmTitle,
          body: l10n.shareLinksRevokeConfirmBody,
          confirmLabel: l10n.shareLinksRevoke,
          icon: Icons.link_off,
        );
        if (!confirmed || !mounted) return;
        await _run(
          () => _controller.revoke(link.id),
          done: l10n.shareLinksRevoked,
          failed: l10n.shareLinksRevokeFailed,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasArchive =
        ref
            .watch(documentDetailProvider(widget.documentId))
            .value
            ?.hasArchive ??
        false;
    final links = ref.watch(shareLinksProvider(widget.documentId));

    String expiryLabel(ShareLinkExpiry expiry) => switch (expiry) {
      ShareLinkExpiry.oneDay => l10n.shareLinksExpiryOneDay,
      ShareLinkExpiry.sevenDays => l10n.shareLinksExpirySevenDays,
      ShareLinkExpiry.thirtyDays => l10n.shareLinksExpiryThirtyDays,
      ShareLinkExpiry.oneYear => l10n.shareLinksExpiryOneYear,
      ShareLinkExpiry.untilRevoked => l10n.shareLinksExpiryUntilRevoked,
    };
    String fileLabel(ShareLinkFileVersion version) => switch (version) {
      ShareLinkFileVersion.archive => l10n.shareLinksFileArchive,
      ShareLinkFileVersion.original => l10n.shareLinksFileOriginal,
    };

    return AppSheetLayout(
      title: l10n.shareLinks,
      scroll: widget.scroll,
      actions: [
        AppButton(
          label: l10n.shareLinksCreate,
          icon: Icons.add_link,
          onPressed: _busy || links.isLoading
              ? null
              : () => _create(hasArchive),
        ),
      ],
      children: [
        AppSectionHeading(l10n.shareLinksNew),
        ...appListSegments([
          AppChoiceListItem<ShareLinkExpiry>(
            title: l10n.shareLinksExpiry,
            tooltip: l10n.shareLinksExpiryTooltip,
            leadingIcon: Icons.schedule,
            choices: ShareLinkExpiry.values,
            label: expiryLabel,
            value: _expiry,
            onSelected: (value) => setState(() => _expiry = value),
          ),
          if (hasArchive)
            AppChoiceListItem<ShareLinkFileVersion>(
              title: l10n.shareLinksFileVersion,
              tooltip: l10n.shareLinksFileVersionTooltip,
              leadingIcon: Icons.description_outlined,
              choices: ShareLinkFileVersion.values,
              label: fileLabel,
              value: _fileVersion,
              onSelected: (value) => setState(() => _fileVersion = value),
            ),
        ]),
        AppSectionHeading(l10n.shareLinksExisting),
        ...switch (links) {
          AsyncValue(:final value?) when value.isEmpty => [
            AppStateView(
              icon: Icons.link_off,
              title: l10n.shareLinksEmptyTitle,
              message: l10n.shareLinksEmptyBody,
            ),
          ],
          AsyncValue(:final value?) => appListSegments([
            for (final link in value)
              _ShareLinkRow(
                link: link,
                enabled: !_busy,
                onAction: (action) => _onLinkAction(link, action),
              ),
          ]),
          AsyncValue(:final error?) => [
            AppStateView.error(
              title: l10n.shareLinksLoadFailed,
              message: errorText(l10n, error),
              actionLabel: l10n.tryAgain,
              onAction: () =>
                  ref.invalidate(shareLinksProvider(widget.documentId)),
            ),
          ],
          _ => [const AppStateView.loading()],
        },
      ],
    );
  }
}

/// One Share Link: its URL, then its status (and the file when it is the
/// original), its downloads and last access, and who created it.
class _ShareLinkRow extends StatelessWidget {
  const _ShareLinkRow({
    required this.link,
    required this.enabled,
    required this.onAction,
  });

  final ShareLink link;
  final bool enabled;
  final ValueChanged<_LinkAction> onAction;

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
    final status = [
      if (!link.expired)
        expiresAt == null
            ? l10n.shareLinksValidUntilRevoked
            : l10n.shareLinksValidUntil(day(expiresAt)),
      if (link.fileVersion == ShareLinkFileVersion.original)
        l10n.shareLinksFileOriginal,
    ].join(' · ');
    final lines = [
      if (status.isNotEmpty) status,
      [
        l10n.shareLinksDownloads(link.downloads),
        if (lastAccessAt != null) l10n.shareLinksLastAccess(day(lastAccessAt)),
      ].join(' · '),
      if (createdBy != null) l10n.shareLinksCreatedBy(createdBy),
    ];
    final usable = !link.expired;
    return AppListItem(
      leading: AppListLeading.tonalIcon(
        usable ? Icons.link : Icons.link_off,
        tone: usable ? AppIconTone.primary : AppIconTone.secondary,
      ),
      // The expired badge sits above the URL, where nothing else does.
      overline: link.expired ? l10n.shareLinksExpired : null,
      title: link.url,
      titleMaxLines: 2,
      subtitle: lines.join('\n'),
      subtitleMaxLines: lines.length,
      isThreeLine: true,
      trailing: AppListTrailing.widget(
        AppActionMenuButton<_LinkAction>(
          tooltip: l10n.shareLinksActions,
          enabled: enabled,
          options: [
            AppMenuOption(
              value: _LinkAction.copy,
              label: l10n.shareLinksCopy,
              icon: Icons.content_copy,
              enabled: usable,
            ),
            AppMenuOption(
              value: _LinkAction.share,
              label: l10n.shareLinksShare,
              icon: Icons.share_outlined,
              enabled: usable,
            ),
            AppMenuOption(
              value: _LinkAction.revoke,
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
