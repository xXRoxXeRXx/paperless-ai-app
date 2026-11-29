import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_delete.dart';
import 'document_delete_feedback.dart';
import 'document_detail_controller.dart';
import 'document_details_view.dart';
import 'document_file_view.dart';

enum _MenuAction { download, share, openInOtherApp, delete }

/// One Document: the file edge to edge in an in-app viewer, its metadata
/// and extracted text in a sheet from the app bar, with download, share,
/// "open in another app" and (when permitted) delete in the app bar's
/// overflow menu and, when the Capabilities allow it, a Document Chat
/// about it.
class DocumentDetailScreen extends ConsumerWidget {
  const DocumentDetailScreen({
    super.key,
    required this.documentId,
    this.besideList = false,
  });

  final int documentId;

  /// Shown beside the Document list on a wide screen, where the list's
  /// own back button leaves both, so this one has none.
  final bool besideList;

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(documentDetailControllerProvider(documentId).notifier)
        .download(fallbackName: l10n.detailFallbackFileName('$documentId'));
    final message = switch (outcome) {
      DownloadOutcome.saved => l10n.detailDownloadSaved,
      DownloadOutcome.failed => l10n.detailDownloadFailed,
      DownloadOutcome.cancelled || DownloadOutcome.unavailable => null,
    };
    if (message != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _handOver(
    BuildContext context,
    WidgetRef ref, {
    required bool share,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(
      documentDetailControllerProvider(documentId).notifier,
    );
    final fallbackName = l10n.detailFallbackFileName('$documentId');
    final outcome = share
        ? await controller.share(fallbackName: fallbackName)
        : await controller.openInOtherApp(fallbackName: fallbackName);
    final message = switch (outcome) {
      HandOverOutcome.noApp => l10n.detailNoAppToOpen,
      HandOverOutcome.failed => l10n.detailHandOverFailed,
      HandOverOutcome.completed || HandOverOutcome.unavailable => null,
    };
    if (message != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final title = ref.read(documentDetailProvider(documentId)).value?.title;
    final confirmed = await confirmDocumentDelete(context, title: title);
    if (!confirmed || !context.mounted) return;
    final messenger = ref.read(appMessengerProvider);
    final localMessenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(documentDetailControllerProvider(documentId).notifier)
        .delete();
    if (result == null) return;
    switch (result.outcome) {
      case DocumentDeleted():
        if (!result.wasSelected && context.mounted && context.canPop()) {
          context.pop();
        }
        messenger.show((l10n) => documentDeleteMessage(l10n, result.outcome));
      case DocumentDeleteFailed():
        if (localMessenger.mounted) {
          localMessenger.showSnackBar(
            SnackBar(
              content: Text(documentDeleteMessage(l10n, result.outcome)),
            ),
          );
        }
    }
  }

  void _onMenuAction(BuildContext context, WidgetRef ref, _MenuAction action) =>
      switch (action) {
        _MenuAction.download => _download(context, ref),
        _MenuAction.share => _handOver(context, ref, share: true),
        _MenuAction.openInOtherApp => _handOver(context, ref, share: false),
        _MenuAction.delete => _delete(context, ref),
      };

  void _openChat(BuildContext context) =>
      context.push(AppRoutes.documentChat(documentId));

  void _showDetails(BuildContext context) => showAppBottomSheet(
    context,
    initialSize: 0.6,
    builder: (context, scroll) =>
        DocumentDetailsView(documentId: documentId, scroll: scroll),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(documentId));
    final file = ref.watch(documentFileProvider(documentId));
    final busy = ref.watch(documentDetailControllerProvider(documentId));
    final gone = _isGone(detail.error);
    final canHandOver = file.hasValue && !busy;
    final caps = ref.watch(capabilitiesProvider).value;
    final canChat = caps?.documentChat.isAvailable ?? false;
    final canDelete =
        !gone &&
        !busy &&
        detail.hasValue &&
        (caps?.canDeleteDocument(libraryId: detail.value!.libraryId) ?? false);
    final menuEnabled = !busy && (file.hasValue || canDelete);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !besideList,
        title: Text(
          detail.value?.title ?? l10n.documentsTitle,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (canChat)
            AppIconButton(
              tooltip: l10n.chatAskAboutDocument,
              icon: Icons.forum_outlined,
              onPressed: () => _openChat(context),
            ),
          if (!gone)
            AppIconButton(
              tooltip: l10n.detailDetails,
              icon: Icons.info_outline,
              onPressed: () => _showDetails(context),
            ),
          AppActionMenuButton<_MenuAction>(
            tooltip: l10n.detailMoreActions,
            enabled: menuEnabled,
            options: [
              AppMenuOption(
                value: _MenuAction.download,
                label: l10n.detailDownload,
                icon: Icons.download_outlined,
                enabled: canHandOver,
              ),
              AppMenuOption(
                value: _MenuAction.share,
                label: l10n.detailShare,
                icon: Icons.share_outlined,
                enabled: canHandOver,
              ),
              AppMenuOption(
                value: _MenuAction.openInOtherApp,
                label: l10n.detailOpenInOtherApp,
                icon: Icons.open_in_new,
                enabled: canHandOver,
              ),
              if (canDelete)
                AppMenuOption(
                  value: _MenuAction.delete,
                  label: l10n.detailDelete,
                  icon: Icons.delete_outline,
                ),
            ],
            onSelected: (action) => _onMenuAction(context, ref, action),
          ),
        ],
      ),
      // Edge to edge below the app bar, clear of the system bars.
      body: SafeArea(
        child: gone
            ? AppStateView(
                icon: Icons.visibility_off_outlined,
                title: l10n.detailNotAvailableTitle,
                message: l10n.detailNotAvailableBody,
              )
            : DocumentFileView(
                documentId: documentId,
                file: file,
                onOpenInOtherApp: canHandOver
                    ? () => _handOver(context, ref, share: false)
                    : null,
              ),
      ),
    );
  }

  /// The Document no longer exists or the API Key may no longer read it,
  /// for example a Source of an older chat answer. Trying again cannot
  /// help, unlike a network failure.
  static bool _isGone(Object? error) =>
      error is NotFoundError || error is ForbiddenError;
}
