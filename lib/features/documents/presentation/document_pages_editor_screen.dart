import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../app/app_messenger.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_pages_repository.dart';
import 'document_detail_controller.dart';
import 'document_page_edit_controller.dart';

/// Draws the image of one page (1 for the first) of a PDF opened by a
/// [PdfPagesLoader].
typedef PdfPageImageBuilder = Widget Function(BuildContext context, int page);

/// Opens the PDF [bytes] on the device and builds [builder] with its number
/// of pages and a [PdfPageImageBuilder]; [loading] while it opens, [error]
/// when it cannot be read.
typedef PdfPagesLoader = Widget Function({
  required Uint8List bytes,
  required String sourceName,
  required Widget Function(
    BuildContext context,
    int pageCount,
    PdfPageImageBuilder pageImage,
  )
  builder,
  required WidgetBuilder loading,
  required WidgetBuilder error,
});

/// Opens PDFs for the page editor: `pdfrx`, which draws the pages on the
/// device for every Instance Type. Tests put a loader without the PDF
/// engine here.
final pdfPagesLoaderProvider = Provider<PdfPagesLoader>(
  (ref) => _pdfrxPagesLoader,
);

Widget _pdfrxPagesLoader({
  required Uint8List bytes,
  required String sourceName,
  required Widget Function(BuildContext, int, PdfPageImageBuilder) builder,
  required WidgetBuilder loading,
  required WidgetBuilder error,
}) => PdfDocumentViewBuilder(
  documentRef: PdfDocumentRefData(bytes, sourceName: sourceName),
  loadingBuilder: loading,
  errorBuilder: (context, _, _) => error(context),
  builder: (context, document) => document == null
      ? loading(context)
      : builder(
          context,
          document.pages.length,
          (context, page) =>
              PdfPageView(document: document, pageNumber: page, maximumDpi: 96),
        ),
);

/// One page as the editor holds it: [page] of the current PDF, turned
/// clockwise by [rotate] degrees.
@immutable
class EditedPage {
  const EditedPage(this.page, {this.rotate = 0});

  final int page;
  final int rotate;

  EditedPage turned(int degrees) =>
      EditedPage(page, rotate: (rotate + degrees) % 360);

  PageEdit toEdit() => PageEdit(page, rotate: rotate);

  @override
  bool operator ==(Object other) =>
      other is EditedPage && other.page == page && other.rotate == rotate;

  @override
  int get hashCode => Object.hash(page, rotate);
}

enum _PageAction { turnLeft, moveEarlier, moveLater, remove }

/// Edit pages: the pages of one Document's PDF as a grid of thumbnails,
/// drawn on the device. The user turns single pages, removes pages (one
/// must remain) and drags pages into a new order (or moves them with the
/// page's menu and screen-reader actions), then saves. Leaving with
/// changes asks first; on Paperless-ngx 2.x saving warns that the
/// original is replaced for good.
class DocumentPagesEditorScreen extends ConsumerStatefulWidget {
  const DocumentPagesEditorScreen({super.key, required this.documentId});

  final int documentId;

  @override
  ConsumerState<DocumentPagesEditorScreen> createState() =>
      _DocumentPagesEditorScreenState();
}

class _DocumentPagesEditorScreenState
    extends ConsumerState<DocumentPagesEditorScreen> {
  /// The pages as the PDF has them; null until it is open.
  List<EditedPage>? _original;
  List<EditedPage> _pages = const [];

  /// Set once saved or discarded, so leaving asks no more.
  bool _leaving = false;

  bool get _changed =>
      _original != null && !listEquals<EditedPage>(_original, _pages);

  void _open(int pageCount) {
    if (_original?.length == pageCount) return;
    final pages = [for (var p = 1; p <= pageCount; p++) EditedPage(p)];
    _original = pages;
    _pages = pages;
  }

  void _turn(int index, int degrees) => setState(() {
    _pages = [..._pages]..[index] = _pages[index].turned(degrees);
  });

  void _remove(int index) {
    if (_pages.length <= 1) return;
    setState(() => _pages = [..._pages]..removeAt(index));
  }

  void _move(int from, int to) {
    if (from == to || to < 0 || to >= _pages.length) return;
    setState(() {
      final pages = [..._pages];
      final page = pages.removeAt(from);
      pages.insert(to, page);
      _pages = pages;
    });
  }

  void _onPageAction(int index, _PageAction action) => switch (action) {
    _PageAction.turnLeft => _turn(index, 270),
    _PageAction.moveEarlier => _move(index, index - 1),
    _PageAction.moveLater => _move(index, index + 1),
    _PageAction.remove => _remove(index),
  };

  Future<void> _confirmLeave() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showAppConfirmDialog(
      context,
      title: l10n.editPagesDiscardTitle,
      body: l10n.editPagesDiscardBody,
      confirmLabel: l10n.editPagesDiscard,
    );
    if (!discard || !mounted) return;
    setState(() => _leaving = true);
    context.pop();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final caps = ref.read(capabilitiesProvider).current;
    if (caps?.pageEditReplacesOriginal ?? false) {
      final replace = await showAppConfirmDialog(
        context,
        title: l10n.editPagesReplaceTitle,
        body: l10n.editPagesReplaceBody,
        confirmLabel: l10n.editPagesReplace,
        icon: Icons.warning_amber_outlined,
      );
      if (!replace || !mounted) return;
    }
    final container = ProviderScope.containerOf(context);
    final messenger = ref.read(appMessengerProvider);
    final localMessenger = ScaffoldMessenger.of(context);
    final documentId = widget.documentId;
    final outcome = await ref
        .read(documentPageEditProvider(documentId).notifier)
        .save([for (final page in _pages) page.toEdit()]);
    if (!mounted) return;
    switch (outcome) {
      case PageEditSaveStored(:final stored, :final canUndo):
        _leaveSaved();
        messenger.show(
          (l10n) => l10n.editPagesSaved,
          actionLabel: canUndo ? (l10n) => l10n.editPagesUndo : null,
          onAction: canUndo
              ? () async {
                  final undone = await container
                      .read(documentPageEditProvider(documentId).notifier)
                      .undo(stored);
                  messenger.show(
                    (l10n) => undone
                        ? l10n.editPagesUndone
                        : l10n.editPagesUndoFailed,
                  );
                }
              : null,
        );
      case PageEditSaveQueued():
        _leaveSaved();
        messenger.show((l10n) => l10n.editPagesProcessing);
      case PageEditSaveFailed(:final error):
        showAppSnackBar(
          localMessenger,
          pageEditErrorText(l10n, error, instanceType: caps?.instanceType),
        );
    }
  }

  void _leaveSaved() {
    setState(() => _leaving = true);
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final file = ref.watch(documentFileProvider(widget.documentId));
    final phase = ref.watch(documentPageEditProvider(widget.documentId));
    final saving = phase != PageEditPhase.idle;
    final loader = ref.watch(pdfPagesLoaderProvider);

    final Widget body = switch (file) {
      AsyncValue(:final value?) when value.isPdf => loader(
        bytes: value.bytes,
        sourceName: 'pages-${widget.documentId}-${value.bytes.length}',
        loading: (_) => const AppStateView.loading(),
        error: (_) => AppStateView(
          icon: Icons.broken_image_outlined,
          title: l10n.editPagesUnreadable,
        ),
        builder: (context, pageCount, pageImage) {
          _open(pageCount);
          return _PageGrid(
            pages: _pages,
            enabled: !saving,
            pageImage: pageImage,
            onTurn: (index) => _turn(index, 90),
            onAction: _onPageAction,
            onMove: _move,
          );
        },
      ),
      AsyncValue(:final value?) when !value.isPdf => AppStateView(
        icon: Icons.broken_image_outlined,
        title: l10n.editPagesUnreadable,
      ),
      AsyncValue(:final error?) => AppStateView.error(
        title: l10n.detailLoadFailed,
        message: errorText(l10n, error),
        actionLabel: l10n.tryAgain,
        onAction: () => ref.invalidate(documentFileProvider(widget.documentId)),
      ),
      _ => const AppStateView.loading(),
    };

    return PopScope(
      canPop: _leaving || !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.editPages),
          bottom: saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: body),
              AppBottomActions(
                children: [
                  AppButton(
                    label: l10n.editPagesSave,
                    icon: Icons.check,
                    onPressed: _changed && !saving ? _save : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The message for an edit the Instance refused: an encrypted or unreadable
/// PDF, pages that no longer match (the Document changed meanwhile),
/// nothing to change, or on Paperless-ngx a user who does not own the
/// Document.
String pageEditErrorText(
  AppLocalizations l10n,
  Object error, {
  InstanceType? instanceType,
}) => switch (error) {
  BadRequestError(code: 'invalid_pdf') => l10n.editPagesInvalidPdf,
  BadRequestError(code: 'invalid_page' || 'no_pages') =>
    l10n.editPagesChangedMeanwhile,
  BadRequestError(:final message?)
      when message.toLowerCase().contains('nothing to change') =>
    l10n.editPagesNothingChanged,
  ForbiddenError() when instanceType == InstanceType.paperlessNgx =>
    l10n.editPagesOwnerOnly,
  _ => errorText(l10n, error),
};

/// The pages as a grid of cards, in their new order.
class _PageGrid extends StatelessWidget {
  const _PageGrid({
    required this.pages,
    required this.enabled,
    required this.pageImage,
    required this.onTurn,
    required this.onAction,
    required this.onMove,
  });

  final List<EditedPage> pages;
  final bool enabled;
  final PdfPageImageBuilder pageImage;
  final ValueChanged<int> onTurn;
  final void Function(int index, _PageAction action) onAction;
  final void Function(int from, int to) onMove;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: listPagePadding.add(
      const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
    ),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: AppPageEditorTokens.tileMaxWidth,
      mainAxisSpacing: AppCardTokens.gridSpacing,
      crossAxisSpacing: AppCardTokens.gridSpacing,
      childAspectRatio: AppPageEditorTokens.tileAspectRatio,
    ),
    itemCount: pages.length,
    itemBuilder: (context, index) {
      final tile = _PageTile(
        key: ValueKey(pages[index].page),
        page: pages[index],
        position: index + 1,
        count: pages.length,
        enabled: enabled,
        image: pageImage(context, pages[index].page),
        onTurn: () => onTurn(index),
        onAction: (action) => onAction(index, action),
      );
      if (!enabled) return tile;
      return DragTarget<int>(
        onWillAcceptWithDetails: (details) => details.data != index,
        onAcceptWithDetails: (details) => onMove(details.data, index),
        builder: (context, candidates, _) => LongPressDraggable<int>(
          data: index,
          feedback: SizedBox(
            width: AppPageEditorTokens.tileMaxWidth * 0.8,
            height:
                AppPageEditorTokens.tileMaxWidth *
                0.8 /
                AppPageEditorTokens.tileAspectRatio,
            child: Material(
              type: MaterialType.transparency,
              child: Opacity(opacity: 0.9, child: tile),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: tile),
          child: candidates.isEmpty
              ? tile
              : DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(
                      AppCardTokens.containerRadius,
                    ),
                  ),
                  child: tile,
                ),
        ),
      );
    },
  );
}

/// One page: its image, turned as edited, the page number, a Turn right
/// button and a menu with Turn left, Move earlier, Move later and Remove.
/// Screen readers get Move earlier and Move later as actions, too.
class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.page,
    required this.position,
    required this.count,
    required this.enabled,
    required this.image,
    required this.onTurn,
    required this.onAction,
  });

  final EditedPage page;
  final int position;
  final int count;
  final bool enabled;
  final Widget image;
  final VoidCallback onTurn;
  final ValueChanged<_PageAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final canEarlier = enabled && position > 1;
    final canLater = enabled && position < count;
    return Semantics(
      label: l10n.editPagesPageSemantics(page.page, position, count),
      customSemanticsActions: {
        if (canEarlier)
          CustomSemanticsAction(label: l10n.editPagesMoveEarlier): () =>
              onAction(_PageAction.moveEarlier),
        if (canLater)
          CustomSemanticsAction(label: l10n.editPagesMoveLater): () =>
              onAction(_PageAction.moveLater),
      },
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: ColoredBox(
                  color: theme.colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacingTokens.sm),
                    child: RotatedBox(
                      quarterTurns: page.rotate ~/ 90,
                      child: image,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacingTokens.smd,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        l10n.editPagesPageLabel(page.page),
                        style: theme.textTheme.labelLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  AppIconButton.compact(
                    icon: Icons.rotate_right,
                    tooltip: l10n.editPagesTurnRight,
                    onPressed: enabled ? onTurn : null,
                  ),
                  AppActionMenuButton<_PageAction>(
                    tooltip: l10n.editPagesPageActions,
                    enabled: enabled,
                    options: [
                      AppMenuOption(
                        value: _PageAction.turnLeft,
                        label: l10n.editPagesTurnLeft,
                        icon: Icons.rotate_left,
                      ),
                      AppMenuOption(
                        value: _PageAction.moveEarlier,
                        label: l10n.editPagesMoveEarlier,
                        icon: Icons.arrow_back,
                        enabled: canEarlier,
                      ),
                      AppMenuOption(
                        value: _PageAction.moveLater,
                        label: l10n.editPagesMoveLater,
                        icon: Icons.arrow_forward,
                        enabled: canLater,
                      ),
                      AppMenuOption(
                        value: _PageAction.remove,
                        label: l10n.editPagesRemove,
                        icon: Icons.delete_outline,
                        enabled: count > 1,
                      ),
                    ],
                    onSelected: onAction,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
