import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../home/presentation/recent_documents.dart';
import '../data/documents_repository.dart';
import 'document_detail_controller.dart';
import 'document_details_view.dart';
import 'document_file_view.dart';
import 'document_list_controller.dart';
import 'document_selection.dart';
import 'semantic_search_controller.dart';

enum _MenuAction { download, share, openInOtherApp, delete }

/// One Document: the file edge to edge in an in-app viewer, its metadata
/// and extracted text in a sheet from the app bar, with download, share,
/// "open in another app" and (when permitted) delete in the app bar's
/// overflow menu and, when the Capabilities allow it, a Document Chat
/// about it.
class DocumentDetailScreen extends ConsumerStatefulWidget {
  const DocumentDetailScreen({
    super.key,
    required this.documentId,
    this.besideList = false,
  });

  final int documentId;

  /// Shown beside the Document list on a wide screen, where the list's
  /// own back button leaves both, so this one has none.
  final bool besideList;

  @override
  ConsumerState<DocumentDetailScreen> createState() =>
      _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends ConsumerState<DocumentDetailScreen> {
  bool _busy = false;

  int get _id => widget.documentId;

  SharedFile? _sharedFile(AppLocalizations l10n) {
    final file = ref.read(documentFileProvider(_id)).value;
    if (file == null) return null;
    return sharedDocumentFile(
      file: file,
      fallbackName: l10n.detailFallbackFileName('$_id'),
      detail: ref.read(documentDetailProvider(_id)).value,
    );
  }

  Future<void> _download() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final shared = _sharedFile(l10n);
    if (shared == null) return;
    final service = ref.read(shareServiceProvider);
    setState(() => _busy = true);
    String? message;
    try {
      if (await service.save(shared)) {
        message = l10n.detailDownloadSaved;
      }
    } catch (_) {
      message = l10n.detailDownloadFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _handOver({required bool share}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final shared = _sharedFile(l10n);
    if (shared == null) return;
    final service = ref.read(shareServiceProvider);
    setState(() => _busy = true);
    String? message;
    try {
      if (share) {
        await service.share(shared);
      } else if (!await service.openInOtherApp(shared)) {
        message = l10n.detailNoAppToOpen;
      }
    } catch (_) {
      message = l10n.detailHandOverFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final title =
        ref.read(documentDetailProvider(_id)).value?.title ??
        l10n.documentsTitle;
    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.delete_outline,
      title: l10n.detailDeleteConfirmTitle,
      body: l10n.detailDeleteConfirmBody(title),
      confirmLabel: l10n.detailDelete,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final repository = ref.read(documentsRepositoryProvider);
    if (repository == null) return;
    final messenger = ref.read(appMessengerProvider);
    final localMessenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await repository.deleteDocument(_id);
      ref.read(documentListProvider.notifier).removeDocument(_id);
      ref.invalidate(recentDocumentsProvider);
      ref.invalidate(semanticResultsProvider);
      ref.invalidate(calendarEventsProvider);
      ref.invalidate(upcomingEventsProvider);
      ref.invalidate(documentDetailProvider(_id));
      ref.invalidate(documentFileProvider(_id));
      ref.invalidate(documentThumbnailProvider(_id));
      await ref.read(chatHistoryProvider.notifier).delete(DocumentChatKey(_id));
      if (ref.read(documentSelectionProvider) == _id) {
        ref.read(documentSelectionProvider.notifier).close();
      } else if (mounted && context.canPop()) {
        context.pop();
      }
      messenger.show((l10n) => l10n.detailDeleted);
    } catch (error) {
      if (mounted) {
        localMessenger.showSnackBar(
          SnackBar(content: Text(l10n.detailDeleteFailed(errorText(l10n, error)))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onMenuAction(_MenuAction action) => switch (action) {
    _MenuAction.download => _download(),
    _MenuAction.share => _handOver(share: true),
    _MenuAction.openInOtherApp => _handOver(share: false),
    _MenuAction.delete => _delete(),
  };

  void _openChat() => context.push(AppRoutes.documentChat(_id));

  void _showDetails() => showAppBottomSheet(
    context,
    initialSize: 0.6,
    builder: (context, scroll) =>
        DocumentDetailsView(documentId: _id, scroll: scroll),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(_id));
    final file = ref.watch(documentFileProvider(_id));
    final gone = _isGone(detail.error);
    final canHandOver = file.hasValue && !_busy;
    final caps = ref.watch(capabilitiesProvider).value;
    final canChat = caps?.documentChat.isAvailable ?? false;
    final canDelete =
        !gone &&
        !_busy &&
        detail.hasValue &&
        (caps?.canDeleteDocument(libraryId: detail.value!.libraryId) ?? false);
    final menuEnabled = !_busy && (file.hasValue || canDelete);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.besideList,
        title: Text(
          detail.value?.title ?? l10n.documentsTitle,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (canChat)
            AppIconButton(
              tooltip: l10n.chatAskAboutDocument,
              icon: Icons.forum_outlined,
              onPressed: _openChat,
            ),
          if (!gone)
            AppIconButton(
              tooltip: l10n.detailDetails,
              icon: Icons.info_outline,
              onPressed: _showDetails,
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
                  destructive: true,
                ),
            ],
            onSelected: _onMenuAction,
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
                documentId: _id,
                file: file,
                onOpenInOtherApp: canHandOver
                    ? () => _handOver(share: false)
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
