import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/connection/connection_value.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/print/printable_pdf.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_passage.dart';
import 'document_delete.dart';
import 'document_delete_feedback.dart';
import 'document_detail_controller.dart';
import 'document_details_view.dart';
import 'document_edit_sheet.dart';
import 'document_file_view.dart';
import 'document_list_controller.dart';
import 'document_notes_sheet.dart';
import 'document_page_edit_controller.dart';
import 'pinned_documents_controller.dart';
import 'share_links_sheet.dart';

/// The actions shown as icons in the app bar while there is room, in the
/// order they are given up when there is not: the first is the first to
/// move into the More menu.
enum _BarAction { search, notes, chat, details }

/// The share of the app bar the title keeps at least, so it stays
/// readable on a phone; icons that would take more move into the menu.
const _titleShare = 0.4;

/// How many of the [_BarAction] icons fit in an app bar [width] wide
/// beside its title (at least [_titleShare] of it), the back button when
/// [hasLeading], and the More button.
int _fittingBarActions(double width, {required bool hasLeading}) {
  final room =
      width * (1 - _titleShare) -
      (hasLeading ? kToolbarHeight : 0) -
      NavigationToolbar.kMiddleSpacing -
      kMinInteractiveDimension;
  return room <= 0 ? 0 : (room / kMinInteractiveDimension).floor();
}

enum _MenuAction {
  search,
  chat,
  notes,
  details,
  togglePin,
  edit,
  editPages,
  download,
  share,
  print,
  shareLinks,
  openInOtherApp,
  delete,
}

/// One Document: the file edge to edge in an in-app viewer (with in-document
/// search for PDFs), its metadata and extracted text in a sheet from the app
/// bar, with Edit details (when permitted), download, share, print (for a
/// PDF or an image), Share Links (when permitted), "open in another app"
/// and (when permitted) delete in the app bar's overflow menu and, when
/// the Capabilities allow it, a Document Chat about it and Edit pages.
/// While the Instance processes edited pages, a progress bar runs under
/// the app bar.
class DocumentDetailScreen extends ConsumerStatefulWidget {
  const DocumentDetailScreen({
    super.key,
    required this.documentId,
    this.besideList = false,
    this.passage,
  });

  final int documentId;

  /// Shown beside the Document list on a wide screen, where the list's
  /// own back button leaves both, so this one has none.
  final bool besideList;

  /// Optional passage from a Chat Source to jump to and highlight in a PDF.
  final DocumentPassage? passage;

  @override
  ConsumerState<DocumentDetailScreen> createState() =>
      _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends ConsumerState<DocumentDetailScreen> {
  bool _searchOpen = false;

  @override
  void didUpdateWidget(DocumentDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.documentId != widget.documentId && _searchOpen) {
      _searchOpen = false;
    }
  }

  Future<void> _download(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(documentDetailControllerProvider(widget.documentId).notifier)
        .download(
          fallbackName: l10n.detailFallbackFileName('${widget.documentId}'),
        );
    final message = switch (outcome) {
      DownloadOutcome.saved => l10n.detailDownloadSaved,
      DownloadOutcome.failed => l10n.detailDownloadFailed,
      DownloadOutcome.cancelled || DownloadOutcome.unavailable => null,
    };
    if (message != null && messenger.mounted) {
      showAppSnackBar(messenger, message);
    }
  }

  Future<void> _handOver(BuildContext context, {required bool share}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(
      documentDetailControllerProvider(widget.documentId).notifier,
    );
    final fallbackName = l10n.detailFallbackFileName('${widget.documentId}');
    final outcome = share
        ? await controller.share(fallbackName: fallbackName)
        : await controller.openInOtherApp(fallbackName: fallbackName);
    final message = switch (outcome) {
      HandOverOutcome.noApp => l10n.detailNoAppToOpen,
      HandOverOutcome.failed => l10n.detailHandOverFailed,
      HandOverOutcome.completed || HandOverOutcome.unavailable => null,
    };
    if (message != null && messenger.mounted) {
      showAppSnackBar(messenger, message);
    }
  }

  Future<void> _print(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(documentDetailControllerProvider(widget.documentId).notifier)
        .print(
          fallbackName: l10n.detailFallbackFileName('${widget.documentId}'),
        );
    // The system print dialog reports completion and cancellation itself.
    if (outcome == PrintOutcome.failed && messenger.mounted) {
      showAppSnackBar(messenger, l10n.detailPrintFailed);
    }
  }

  Future<void> _delete(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final title = ref
        .read(documentDetailProvider(widget.documentId))
        .value
        ?.title;
    final confirmed = await confirmDocumentDelete(context, ref, title: title);
    if (!confirmed || !context.mounted) return;
    final messenger = ref.read(appMessengerProvider);
    final localMessenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(documentDetailControllerProvider(widget.documentId).notifier)
        .delete();
    if (result == null) return;
    switch (result.outcome) {
      case DocumentDeleted():
        if (!result.wasSelected && context.mounted && context.canPop()) {
          context.pop();
        }
        messenger.show((l10n) => l10n.detailDeleted);
      case DocumentDeleteFailed(:final error):
        if (localMessenger.mounted) {
          showAppSnackBar(
            localMessenger,
            l10n.detailDeleteFailed(errorText(l10n, error)),
          );
        }
      case DocumentDeleteCutOff():
        break;
    }
  }

  Future<void> _togglePin(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(pinnedDocumentsProvider.notifier);
    final isPinned = ref.read(isDocumentPinnedProvider(widget.documentId));

    if (isPinned) {
      await notifier.unpin(widget.documentId);
      if (messenger.mounted) {
        showAppSnackBar(messenger, l10n.detailUnpinned);
      }
      return;
    }

    final detail = ref.read(documentDetailProvider(widget.documentId)).value;
    final file = ref.read(documentFileProvider(widget.documentId)).value;
    final metadata = ref.read(documentMetadataProvider).currentValue;
    final correspondent = detail?.correspondentId == null
        ? null
        : metadata?.correspondentName(
            detail!.correspondentId!,
            libraryId: detail.libraryId,
          );
    final title =
        detail?.title ?? l10n.detailFallbackFileName('${widget.documentId}');

    final outcome = await notifier.pin(
      widget.documentId,
      title: title,
      correspondent: correspondent,
      fileBytes: file?.bytes,
    );
    if (!messenger.mounted) return;
    final message = switch (outcome) {
      PinOutcome.pinned => l10n.detailPinned,
      PinOutcome.failed => l10n.detailPinFailed,
      PinOutcome.cutOff => null,
    };
    if (message != null) showAppSnackBar(messenger, message);
  }

  void _onMenuAction(BuildContext context, _MenuAction action) =>
      switch (action) {
        _MenuAction.search => _toggleSearch(),
        _MenuAction.chat => _openChat(context),
        _MenuAction.notes => _showNotes(context),
        _MenuAction.details => _showDetails(context),
        _MenuAction.togglePin => _togglePin(context),
        _MenuAction.edit => showDocumentEditSheet(
          context,
          ref,
          widget.documentId,
        ),
        _MenuAction.editPages => context.push(
          AppRoutes.documentPages(widget.documentId),
        ),
        _MenuAction.download => _download(context),
        _MenuAction.share => _handOver(context, share: true),
        _MenuAction.print => _print(context),
        _MenuAction.shareLinks => _showShareLinks(context),
        _MenuAction.openInOtherApp => _handOver(context, share: false),
        _MenuAction.delete => _delete(context),
      };

  void _openChat(BuildContext context) =>
      context.push(AppRoutes.documentChat(widget.documentId));

  void _showDetails(BuildContext context) => showAppBottomSheet(
    context,
    initialSize: 0.6,
    builder: (context, scroll) =>
        DocumentDetailsView(documentId: widget.documentId, scroll: scroll),
  );

  void _showNotes(BuildContext context) => showAppBottomSheet(
    context,
    initialSize: 0.6,
    builder: (context, scroll) =>
        DocumentNotesSheet(documentId: widget.documentId, scroll: scroll),
  );

  void _showShareLinks(BuildContext context) => showAppBottomSheet(
    context,
    builder: (context, scroll) =>
        ShareLinksSheet(documentId: widget.documentId, scroll: scroll),
  );

  void _toggleSearch() => setState(() => _searchOpen = !_searchOpen);

  void _closeSearch() {
    if (_searchOpen) setState(() => _searchOpen = false);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildScreen(context, constraints.maxWidth),
  );

  /// The screen, [width] wide: as wide as its app bar.
  Widget _buildScreen(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(widget.documentId));
    final file = ref.watch(documentFileProvider(widget.documentId));
    final pinned = ref.watch(pinnedDocumentProvider(widget.documentId));
    final isPinned = pinned != null;
    final busy = ref.watch(documentDetailControllerProvider(widget.documentId));
    final gone = _isGone(detail.error);
    final canHandOver = file.hasValue && !busy;
    // Shown, disabled, while the file loads; hidden once it turns out to be
    // a type that cannot be printed.
    final showPrint =
        !file.hasValue || PrintablePdf.supports(file.value!.mimeType);
    final canPin = isPinned || (!gone && (file.hasValue || detail.hasValue));
    final canSearch = !gone && (file.value?.isPdf ?? false);
    final caps = ref.watch(capabilitiesProvider).current;
    final canChat = !gone && (caps?.documentChat.isAvailable ?? false);
    final canNotes = !gone && (caps?.canReadNotes ?? false);
    final noteCount = detail.value?.noteCount ?? 0;
    final canDelete =
        !gone &&
        !busy &&
        detail.hasValue &&
        (caps?.canDeleteDocument(
              libraryId: detail.value!.libraryId,
              userCanChange: detail.value!.userCanChange,
            ) ??
            false);
    final canShareLinks =
        !gone &&
        detail.hasValue &&
        (caps?.canShareLinks(
              libraryId: detail.value!.libraryId,
              userCanChange: detail.value!.userCanChange,
            ) ??
            false);
    final canEdit =
        !gone &&
        detail.hasValue &&
        (caps?.canEditDocument(
              libraryId: detail.value!.libraryId,
              userCanChange: detail.value!.userCanChange,
            ) ??
            false);
    final pagePhase = ref.watch(
      documentPageEditProvider((
        account: ref.watch(activeAccountIdProvider),
        id: widget.documentId,
      )),
    );
    final canEditPages =
        !gone &&
        detail.hasValue &&
        (caps?.canEditPages(
              libraryId: detail.value!.libraryId,
              userCanChange: detail.value!.userCanChange,
              mimeType: detail.value!.mimeType,
              hasArchive: detail.value!.hasArchive,
            ) ??
            false);
    // The icons that fit beside a readable title; the rest move into the
    // More menu, the first given up first.
    final available = [
      if (canSearch) _BarAction.search,
      if (canNotes) _BarAction.notes,
      if (canChat) _BarAction.chat,
      if (!gone) _BarAction.details,
    ];
    final fitting = _fittingBarActions(
      width,
      hasLeading: !widget.besideList,
    ).clamp(0, available.length);
    final inBar = available.skip(available.length - fitting).toSet();
    final inMenu = available.where((a) => !inBar.contains(a)).toSet();
    final menuEnabled =
        inMenu.isNotEmpty ||
        (!busy &&
            (canPin ||
                file.hasValue ||
                canDelete ||
                canShareLinks ||
                canEdit ||
                canEditPages));

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.besideList,
        title: Text(
          detail.value?.title ?? pinned?.title ?? l10n.documentsTitle,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: pagePhase == PageEditPhase.processing
            ? PreferredSize(
                preferredSize: const Size.fromHeight(AppSizeTokens.progressBar),
                child: LinearProgressIndicator(
                  semanticsLabel: l10n.editPagesProcessing,
                ),
              )
            : null,
        actions: [
          if (inBar.contains(_BarAction.search))
            AppIconButton(
              tooltip: l10n.detailSearchInDocument,
              icon: Icons.search,
              onPressed: _toggleSearch,
            ),
          if (inBar.contains(_BarAction.chat))
            AppIconButton(
              tooltip: l10n.chatAskAboutDocument,
              icon: Icons.forum_outlined,
              onPressed: () => _openChat(context),
            ),
          if (inBar.contains(_BarAction.notes))
            AppIconButton.widget(
              tooltip: l10n.notesTitle,
              icon: Badge.count(
                count: noteCount,
                isLabelVisible: noteCount > 0,
                child: const Icon(Icons.sticky_note_2_outlined),
              ),
              onPressed: () => _showNotes(context),
            ),
          if (inBar.contains(_BarAction.details))
            AppIconButton(
              tooltip: l10n.detailDetails,
              icon: Icons.info_outline,
              onPressed: () => _showDetails(context),
            ),
          AppActionMenuButton<_MenuAction>(
            tooltip: l10n.detailMoreActions,
            enabled: menuEnabled,
            options: [
              // The app bar icons that did not fit, in the bar's order.
              if (inMenu.contains(_BarAction.search))
                AppMenuOption(
                  value: _MenuAction.search,
                  label: l10n.detailSearchInDocument,
                  icon: Icons.search,
                ),
              if (inMenu.contains(_BarAction.chat))
                AppMenuOption(
                  value: _MenuAction.chat,
                  label: l10n.chatAskAboutDocument,
                  icon: Icons.forum_outlined,
                ),
              if (inMenu.contains(_BarAction.notes))
                AppMenuOption(
                  value: _MenuAction.notes,
                  label: noteCount > 0
                      ? l10n.detailNotesWithCount(noteCount)
                      : l10n.notesTitle,
                  icon: Icons.sticky_note_2_outlined,
                ),
              if (inMenu.contains(_BarAction.details))
                AppMenuOption(
                  value: _MenuAction.details,
                  label: l10n.detailDetails,
                  icon: Icons.info_outline,
                ),
              if (canPin)
                AppMenuOption(
                  value: _MenuAction.togglePin,
                  label: isPinned ? l10n.detailUnpin : l10n.detailPin,
                  icon: isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                  enabled: !busy,
                ),
              if (canEdit)
                AppMenuOption(
                  value: _MenuAction.edit,
                  label: l10n.editDetails,
                  icon: Icons.edit_outlined,
                  enabled: !busy,
                ),
              if (canEditPages)
                AppMenuOption(
                  value: _MenuAction.editPages,
                  label: l10n.editPages,
                  icon: Icons.edit_document,
                  enabled: !busy && pagePhase == PageEditPhase.idle,
                ),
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
              if (showPrint)
                AppMenuOption(
                  value: _MenuAction.print,
                  label: l10n.detailPrint,
                  icon: Icons.print_outlined,
                  enabled: canHandOver,
                ),
              if (canShareLinks)
                AppMenuOption(
                  value: _MenuAction.shareLinks,
                  label: l10n.shareLinks,
                  icon: Icons.link,
                  enabled: !busy,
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
            onSelected: (action) => _onMenuAction(context, action),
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
                documentId: widget.documentId,
                file: file,
                passage: widget.passage,
                searchOpen: _searchOpen && canSearch,
                onCloseSearch: _closeSearch,
                onOpenInOtherApp: canHandOver
                    ? () => _handOver(context, share: false)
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
