import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_choice_list_item.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_sheet_layout.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/share_link.dart';
import 'document_detail_controller.dart';
import 'share_link_row.dart';
import 'share_links_controller.dart';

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
      showAppSnackBar(messenger, message);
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

  Future<void> _onLinkAction(ShareLink link, ShareLinkAction action) {
    final l10n = AppLocalizations.of(context);
    return handleShareLinkAction(
      context,
      ref,
      link,
      action,
      onRevoke: () => _run(
        () => _controller.revoke(link.id),
        done: l10n.shareLinksRevoked,
        failed: l10n.shareLinksRevokeFailed,
      ),
    );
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
    final canRevoke =
        ref.watch(capabilitiesProvider).current?.canRevokeShareLinks ?? false;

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
            enabled: !_busy,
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
              enabled: !_busy,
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
              ShareLinkRow(
                link: link,
                enabled: !_busy,
                canRevoke: canRevoke,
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
