import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../app/app_messenger.dart';
import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_switch_list_item.dart';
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

enum _PageAction {
  turnLeft,
  moveEarlier,
  moveLater,
  splitBefore,
  unsplit,
  remove,
}

/// Edit pages: the pages of one Document's PDF, as the Instance holds it
/// now, as a grid of thumbnails drawn on the device. The user turns single
/// pages, removes pages (one must remain) and drags pages into a new order
/// (or moves them with the page's menu and screen-reader actions), then
/// saves. Where the Capabilities allow it, split marks before pages make
/// each part a new Document when saved (a sheet asks whether the original
/// goes to the Trash). Leaving with changes asks first; on Paperless-ngx
/// 2.x saving an edit warns that the original is replaced for good.
class DocumentPagesEditorScreen extends ConsumerStatefulWidget {
  const DocumentPagesEditorScreen({super.key, required this.documentId});

  final int documentId;

  @override
  ConsumerState<DocumentPagesEditorScreen> createState() =>
      _DocumentPagesEditorScreenState();
}

class _DocumentPagesEditorScreenState
    extends ConsumerState<DocumentPagesEditorScreen> {
  /// Numbers the files opened by any editor: `pdfrx` tells PDFs apart by
  /// their name only.
  static int _filesOpened = 0;

  /// The file whose pages are edited; null until it is loaded.
  EditableDocumentFile? _file;
  int _fileNumber = 0;

  /// The pages as the PDF has them; null until it is open.
  List<EditedPage>? _original;
  List<EditedPage> _pages = const [];

  /// The positions (from 1, before the last page) a new Document starts
  /// at: a split mark before the page there. Marks stay in place while
  /// pages move; every part keeps at least one page.
  Set<int> _splits = const {};

  /// Set once saved or discarded, so leaving asks no more.
  bool _leaving = false;

  bool get _changed =>
      _original != null &&
      (_splits.isNotEmpty || !listEquals<EditedPage>(_original, _pages));

  /// The pages in their parts: one part without split marks.
  List<List<EditedPage>> get _parts {
    final starts = [0, ..._splits.toList()..sort(), _pages.length];
    return [
      for (var i = 0; i + 1 < starts.length; i++)
        _pages.sublist(starts[i], starts[i + 1]),
    ];
  }

  /// Edits [loaded] from now on. Changes made to another file go: their
  /// page numbers mean other pages in this one.
  void _use(EditableDocumentFile loaded) {
    final before = _file;
    if (identical(before?.file, loaded.file)) return;
    if (before != null &&
        before.revision == loaded.revision &&
        listEquals(before.file.bytes, loaded.file.bytes)) {
      return;
    }
    _file = loaded;
    _fileNumber = ++_filesOpened;
    _original = null;
    _pages = const [];
    _splits = const {};
  }

  void _open(int pageCount) {
    if (_original?.length == pageCount) return;
    final pages = [for (var p = 1; p <= pageCount; p++) EditedPage(p)];
    _original = pages;
    _pages = pages;
    // Marks of the PDF before would split the wrong pages, or none.
    _splits = const {};
  }

  void _turn(int index, int degrees) => setState(() {
    _pages = [..._pages]..[index] = _pages[index].turned(degrees);
  });

  void _remove(int index) {
    if (_pages.length <= 1) return;
    setState(() {
      _pages = [..._pages]..removeAt(index);
      // Marks after the page move up with the pages; one that would end
      // a part without pages, or start none, goes.
      _splits = {
        for (final split in _splits)
          if ((split > index ? split - 1 : split) case final at
              when at > 0 && at < _pages.length)
            at,
      };
    });
  }

  void _toggleSplit(int index, {required bool split}) {
    if (index <= 0 || index >= _pages.length) return;
    setState(
      () =>
          _splits = split ? {..._splits, index} : ({..._splits}..remove(index)),
    );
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
    _PageAction.splitBefore => _toggleSplit(index, split: true),
    _PageAction.unsplit => _toggleSplit(index, split: false),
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
    if (_splits.isNotEmpty) return _split();
    final l10n = AppLocalizations.of(context);
    // Read before asking: pages and revision of the same file.
    final revision = _file?.revision;
    final pages = [for (final page in _pages) page.toEdit()];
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
    final account = ref.read(activeAccountIdProvider);
    final edited = (account: account, id: widget.documentId);
    final outcome = await ref
        .read(documentPageEditProvider(edited).notifier)
        .save(pages, revision: revision);
    if (!mounted) return;
    switch (outcome) {
      case PageEditSaveStored(:final stored, :final canUndo):
        _leaveSaved();
        messenger.show(
          (l10n) => l10n.editPagesSaved,
          actionLabel: canUndo ? (l10n) => l10n.editPagesUndo : null,
          onAction: canUndo
              ? () async {
                  // The same id is another Document in another Account.
                  if (container.read(activeAccountIdProvider) != account) {
                    return;
                  }
                  final outcome = await container
                      .read(documentPageEditProvider(edited).notifier)
                      .undo(stored);
                  messenger.show(
                    (l10n) => switch (outcome) {
                      PageEditUndoOutcome.undone => l10n.editPagesUndone,
                      PageEditUndoOutcome.failed => l10n.editPagesUndoFailed,
                      PageEditUndoOutcome.unknown =>
                        l10n.editPagesOutcomeUnknown,
                    },
                  );
                }
              : null,
        );
      case PageEditSaveQueued():
        _leaveSaved();
        messenger.show((l10n) => l10n.editPagesProcessing);
      case PageEditSaveUnknown():
        // Saving again could edit pages already edited.
        _leaveSaved();
        messenger.show((l10n) => l10n.editPagesOutcomeUnknown);
      case PageEditSaveFailed(:final error):
        showAppSnackBar(
          localMessenger,
          pageEditErrorText(l10n, error, instanceType: caps?.instanceType),
        );
    }
  }

  /// Asks how to split (whether the original goes to the Trash), then
  /// makes each part a new Document.
  Future<void> _split() async {
    final l10n = AppLocalizations.of(context);
    final caps = ref.read(capabilitiesProvider).current;
    final detail = ref.read(documentDetailProvider(widget.documentId)).value;
    final parts = _parts;
    final revision = _file?.revision;
    bool? trash;
    await showCompactAppBottomSheet(
      context,
      builder: (context) => _SplitSheet(
        count: parts.length,
        canTrash:
            caps?.canTrashSplitOriginal(libraryId: detail?.libraryId) ?? false,
        onSplit: (choice) => trash = choice,
      ),
    );
    final deleteOriginal = trash;
    if (deleteOriginal == null || !mounted) return;
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context);
    final account = ref.read(activeAccountIdProvider);
    final messenger = ref.read(appMessengerProvider);
    final localMessenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(
          documentPageEditProvider((account: account, id: widget.documentId))
              .notifier,
        )
        .split(
          [
            for (final part in parts) [for (final page in part) page.toEdit()],
          ],
          deleteOriginal: deleteOriginal,
          revision: revision,
        );
    if (!mounted) return;
    switch (outcome) {
      case PageSplitDone(:final documents):
        _leaveAfterSplit(deleteOriginal: deleteOriginal);
        messenger.show(
          (l10n) => l10n.editPagesSplitDone(parts.length),
          actionLabel: documents.isEmpty
              ? null
              : (l10n) => l10n.editPagesSplitOpen,
          onAction: documents.isEmpty
              ? null
              : () {
                  // The same id is another Document in another Account.
                  if (container.read(activeAccountIdProvider) != account) {
                    return;
                  }
                  router.go(AppRoutes.documentDetail(documents.first));
                },
        );
      case PageSplitProcessing():
        _leaveAfterSplit(deleteOriginal: deleteOriginal);
        messenger.show((l10n) => l10n.editPagesSplitProcessing);
      case PageSplitPagesUnknown():
        _leaveSaved();
        messenger.show((l10n) => l10n.editPagesOutcomeUnknown);
      case PageSplitUnknown(originalMayHaveChanged: true):
        // Back to the original, which is to be checked too.
        _leaveSaved();
        messenger.show((l10n) => l10n.editPagesSplitOriginalOutcomeUnknown);
      case PageSplitUnknown():
        // Splitting again could make the new Documents twice.
        _leaveAfterSplit(deleteOriginal: deleteOriginal);
        messenger.show((l10n) => l10n.editPagesSplitOutcomeUnknown);
      case PageSplitFailed(:final error):
        showAppSnackBar(
          localMessenger,
          error is ForbiddenError &&
                  deleteOriginal &&
                  caps?.instanceType == InstanceType.paperlessNgx
              ? l10n.editPagesSplitOwnerOnly
              : pageEditErrorText(
                  l10n,
                  error,
                  instanceType: caps?.instanceType,
                ),
        );
    }
  }

  void _leaveSaved() {
    setState(() => _leaving = true);
    context.pop();
  }

  /// Back to the Document, or to the Document list when it goes to the
  /// Trash.
  void _leaveAfterSplit({required bool deleteOriginal}) {
    setState(() => _leaving = true);
    if (deleteOriginal) {
      context.go(AppRoutes.documents);
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final loading = ref.watch(editableDocumentFileProvider(widget.documentId));
    // While it loads again or failed to, the file before is not offered.
    final loaded = loading.isLoading || loading.hasError ? null : loading.value;
    if (loaded != null) _use(loaded);
    final phase = ref.watch(
      documentPageEditProvider((
        account: ref.watch(activeAccountIdProvider),
        id: widget.documentId,
      )),
    );
    final saving = phase != PageEditPhase.idle;
    final loader = ref.watch(pdfPagesLoaderProvider);
    final detail = ref.watch(documentDetailProvider(widget.documentId)).value;
    final canSplit =
        detail != null &&
        (ref
                .watch(capabilitiesProvider)
                .current
                ?.canSplitDocument(
                  libraryId: detail.libraryId,
                  userCanChange: detail.userCanChange,
                  mimeType: detail.mimeType,
                  hasArchive: detail.hasArchive,
                ) ??
            false);

    final Widget body = switch (loading) {
      AsyncValue(isLoading: true) => const AppStateView.loading(),
      AsyncValue(:final error?) => AppStateView.error(
        title: l10n.editPagesLoadFailed,
        message: errorText(l10n, error),
        actionLabel: l10n.tryAgain,
        onAction: () =>
            ref.invalidate(editableDocumentFileProvider(widget.documentId)),
      ),
      AsyncValue(value: (:final file, revision: _)) when file.isPdf => loader(
        bytes: file.bytes,
        sourceName: 'pages-${widget.documentId}-$_fileNumber',
        loading: (_) => const AppStateView.loading(),
        error: (_) => AppStateView(
          icon: Icons.broken_image_outlined,
          title: l10n.editPagesUnreadable,
        ),
        builder: (context, pageCount, pageImage) {
          _open(pageCount);
          return _PageGrid(
            pages: _pages,
            splits: _splits,
            canSplit: canSplit,
            enabled: !saving,
            pageImage: pageImage,
            onTurn: (index) => _turn(index, 90),
            onAction: _onPageAction,
            onMove: _move,
          );
        },
      ),
      _ => AppStateView(
        icon: Icons.broken_image_outlined,
        title: l10n.editPagesUnreadable,
      ),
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
                    label: _splits.isEmpty
                        ? l10n.editPagesSave
                        : l10n.editPagesSplitAction,
                    icon: Icons.check,
                    onPressed: loaded != null && _changed && !saving
                        ? _save
                        : null,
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
  DocumentFileChangedError() => l10n.editPagesChangedMeanwhile,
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
    required this.splits,
    required this.canSplit,
    required this.enabled,
    required this.pageImage,
    required this.onTurn,
    required this.onAction,
    required this.onMove,
  });

  final List<EditedPage> pages;
  final Set<int> splits;
  final bool canSplit;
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
      // The part the page is in, from 1; null without split marks.
      final part = splits.isEmpty
          ? null
          : 1 + splits.where((split) => split <= index).length;
      final tile = _PageTile(
        key: ValueKey(pages[index].page),
        page: pages[index],
        position: index + 1,
        count: pages.length,
        part: part,
        startsPart: part != null && (index == 0 || splits.contains(index)),
        canSplit: canSplit && index > 0,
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
/// button and a menu with Turn left, Move earlier, Move later, the split
/// mark before it and Remove. Screen readers get Move earlier and Move
/// later as actions, too. The first page of each part, once there are
/// split marks, names its new Document above the image.
class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.page,
    required this.position,
    required this.count,
    required this.part,
    required this.startsPart,
    required this.canSplit,
    required this.enabled,
    required this.image,
    required this.onTurn,
    required this.onAction,
  });

  final EditedPage page;
  final int position;
  final int count;

  /// The new Document the page goes to, from 1; null without split marks.
  final int? part;
  final bool startsPart;

  /// A split mark may go before the page (not the first one).
  final bool canSplit;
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
      label: part == null
          ? l10n.editPagesPageSemantics(page.page, position, count)
          : l10n.editPagesPageInPartSemantics(
              page.page,
              position,
              count,
              part!,
            ),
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
            if (startsPart)
              ExcludeSemantics(
                child: ColoredBox(
                  color: theme.colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacingTokens.smd,
                      vertical: AppSpacingTokens.xs,
                    ),
                    child: Row(
                      spacing: AppSpacingTokens.xs,
                      children: [
                        Icon(
                          position == 1
                              ? Icons.description_outlined
                              : Icons.content_cut,
                          size: AppPageEditorTokens.partIconSize,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                        Expanded(
                          child: Text(
                            l10n.editPagesPartLabel(part!),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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
                      if (canSplit)
                        startsPart
                            ? AppMenuOption(
                                value: _PageAction.unsplit,
                                label: l10n.editPagesRemoveSplit,
                                icon: Icons.link,
                              )
                            : AppMenuOption(
                                value: _PageAction.splitBefore,
                                label: l10n.editPagesSplitBefore,
                                icon: Icons.content_cut,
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

/// Before splitting: how many new Documents there will be, whether the
/// original goes to the Trash (only when the user may delete it; off by
/// default) and Split. [onSplit] gets that choice when the user splits.
class _SplitSheet extends StatefulWidget {
  const _SplitSheet({
    required this.count,
    required this.canTrash,
    required this.onSplit,
  });

  final int count;
  final bool canTrash;
  final ValueChanged<bool> onSplit;

  @override
  State<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<_SplitSheet> {
  bool _trash = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacingTokens.sm,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.editPagesSplitTitle(widget.count),
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              Text(
                l10n.editPagesSplitBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (widget.canTrash) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Padding(
            padding: listPagePadding,
            child: AppSegmentedList(
              children: [
                AppSwitchListItem(
                  title: l10n.editPagesSplitTrash,
                  leadingIcon: Icons.delete_outline,
                  value: _trash,
                  onChanged: (on) => setState(() => _trash = on),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacingTokens.md),
        AppBottomActions(
          children: [
            AppButton(
              label: l10n.editPagesSplitAction,
              icon: Icons.content_cut,
              onPressed: () {
                widget.onSplit(_trash);
                Navigator.of(context).pop();
              },
            ),
            AppButton(
              label: l10n.cancel,
              style: AppButtonStyle.text,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }
}
