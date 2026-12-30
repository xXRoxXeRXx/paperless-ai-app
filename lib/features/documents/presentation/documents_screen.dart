import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/iso_day.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_edge_to_edge_scaffold.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_nested_page.dart';
import '../../../core/widgets/app_progress_bar.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../shell/presentation/app_shell.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'active_filter_chips.dart';
import 'document_bulk_edit_button.dart';
import 'document_delete_feedback.dart';
import 'document_detail_screen.dart';
import 'document_filter_sheet.dart';
import 'document_list_controller.dart';
import 'document_list_view.dart';
import 'document_merge_sheet.dart';
import 'document_multiselect.dart';
import 'document_selection.dart';
import 'document_sort_button.dart';
import 'document_view_mode.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';
import 'recent_searches.dart';
import 'saved_views_controller.dart';
import 'saved_views_sheet.dart';
import 'semantic_search_controller.dart';

/// The Document list and the Document opened from it.
///
/// On wide screens ([AppBreakpoints.isExpanded]) the list and the opened
/// Document sit side by side; on narrow ones the opened Document is pushed
/// as a page over the list, with the platform's page transition and back
/// gesture, and back returns to the list. The opened Document is the
/// [documentSelectionProvider], and both panes keep their state when a
/// rotation switches the layout, so the selection and the list's scroll
/// position survive it.
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  // Keep each pane's state while the layout moves it.
  final _listKey = GlobalKey();
  final _detailKey = GlobalKey();
  final _pagesKey = GlobalKey<NavigatorState>();

  static const _listPage = ValueKey('documents.list');
  static const _detailPage = ValueKey('documents.detail');

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(documentSelectionProvider);
    final isMultiselect = ref.watch(documentMultiselectActiveProvider);
    // On a narrow screen the list is the first of its own pages, so its
    // app bar offers back only when told to leave the Documents route.
    final canLeave = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final wide = AppBreakpoints.isExpanded(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final list = KeyedSubtree(
          key: _listKey,
          child: _DocumentListPane(
            onLeave: !wide && canLeave
                ? () => Navigator.of(this.context).maybePop()
                : null,
          ),
        );
        final detail = selected == null
            ? null
            : KeyedSubtree(
                key: _detailKey,
                child: DocumentDetailScreen(
                  key: ValueKey(selected),
                  documentId: selected,
                  besideList: wide,
                ),
              );
        if (wide) {
          // Each pane pads only for the system bars at its outer side.
          final listAtLeft = Directionality.of(context) == TextDirection.ltr;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                // The navigation rail and a cutout beside it can leave less
                // than two such panes: then each takes half.
                width: math.min(
                  AppBreakpoints.listPaneWidth,
                  constraints.maxWidth / 2,
                ),
                child: MediaQuery.removePadding(
                  context: context,
                  removeRight: listAtLeft,
                  removeLeft: !listAtLeft,
                  child: list,
                ),
              ),
              const VerticalDivider(width: AppSizeTokens.hairline),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: listAtLeft,
                  removeRight: !listAtLeft,
                  child: detail ?? const _NoneOpen(),
                ),
              ),
            ],
          );
        }
        return NavigatorPopHandler(
          // System back closes the opened Document or exits multiselect,
          // not the list.
          enabled: detail != null || isMultiselect,
          onPopWithResult: (_) {
            if (detail != null) {
              _pagesKey.currentState?.maybePop();
            } else {
              ref.read(documentMultiselectProvider.notifier).dismissOrCancel();
            }
          },
          child: Navigator(
            key: _pagesKey,
            pages: [
              MaterialPage<void>(key: _listPage, child: list),
              if (detail != null)
                AppNestedPage<void>(key: _detailPage, child: detail),
            ],
            onDidRemovePage: (page) {
              // Back or the swipe closed the Document; once the selection
              // is already closed there is nothing left to do.
              if (page.key == _detailPage &&
                  ref.read(documentSelectionProvider) != null) {
                ref.read(documentSelectionProvider.notifier).close();
              }
            },
          ),
        );
      },
    );
  }
}

/// The list with its controls.
///
/// Built from slots so each control lives in its own file: the search
/// header (keyword search, the button to the semantic search sheet,
/// filters), the Library scope bar and the sort button change the shared
/// query; the list follows it. Semantic search lives in its own bottom
/// sheet and does not change the list.
class _DocumentListPane extends ConsumerWidget {
  const _DocumentListPane({this.onLeave});

  /// Leaves the Documents route from a list that is the first of its own
  /// pages; null where the app bar finds back on its own.
  final VoidCallback? onLeave;

  Future<void> _downloadSelected(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final multiselect = ref.read(documentMultiselectProvider);
    if (!multiselect.isActive || multiselect.isBusy) return;

    final day = formatIsoDay(ref.read(nowProvider)());
    final outcome = await ref
        .read(documentMultiselectProvider.notifier)
        .downloadSelected(fallbackFileName: 'documents-$day.zip');
    if (outcome == null || !messenger.mounted) return;
    final message = switch (outcome) {
      ZipDownloadSaved() => l10n.documentsDownloadSaved,
      ZipDownloadTooMany(:final limit) => l10n.documentsDownloadTooMany(limit),
      ZipDownloadTooLarge() => l10n.documentsDownloadTooLarge,
      ZipDownloadFailed(:final error) => l10n.documentsDownloadFailed(
        errorText(l10n, error),
      ),
      ZipDownloadCancelled() => null,
    };
    if (message != null) {
      showAppSnackBar(messenger, message);
    }
  }

  Future<void> _confirmAndDeleteSelected(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final multiselect = ref.read(documentMultiselectProvider);
    final ids = multiselect.selectedIds;
    if (ids.isEmpty || multiselect.isBusy) return;

    final title = ids.length == 1
        ? ref
              .read(documentListProvider)
              .value
              ?.items
              .where((item) => item.id == ids.single)
              .firstOrNull
              ?.title
        : null;
    final confirmed = await confirmDocumentDelete(
      context,
      ref,
      count: ids.length,
      title: title,
    );
    if (!confirmed || !context.mounted) return;

    final result = await ref
        .read(documentMultiselectProvider.notifier)
        .deleteSelected();
    if (result == null || !context.mounted) return;
    showAppSnackBar(messenger, batchDeleteMessage(l10n, result));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final overlayStyle = edgeToEdgeOverlayStyle(context);
    final multiselect = ref.watch(documentMultiselectProvider);
    final caps = ref.watch(capabilitiesProvider).current;
    final viewOpen = ref.watch(openSavedViewProvider) != null;
    final loadedItems = ref.watch(
      documentListProvider.select((s) => s.value?.items),
    );

    // While the search field has the focus, the keyword Recent Searches
    // matching its words take the place of the list.
    final draft = ref.watch(documentsSearchDraftProvider);
    final recents = draft == null || multiselect.isActive
        ? const <String>[]
        : recentSearchesMatching(
            ref.watch(searchHistoryProvider(SearchKind.keyword)).value ??
                const [],
            draft,
          );

    final canDownloadZip = caps?.canDownloadZip ?? false;
    final canDeleteAny = caps?.canDelete ?? false;
    final deletableIds = {
      if (loadedItems != null)
        for (final item in loadedItems)
          if (caps?.canDeleteDocument(
                libraryId: item.libraryId,
                userCanChange: item.userCanChange,
              ) ??
              false)
            item.id,
    };
    final selectableIds = [
      if (loadedItems != null)
        for (final item in loadedItems)
          if (caps?.canSelectDocument(
                libraryId: item.libraryId,
                userCanChange: item.userCanChange,
              ) ??
              false)
            item.id,
    ];
    final allSelected =
        selectableIds.isNotEmpty && selectableIds.every(multiselect.isSelected);
    final allSelectedDeletable =
        canDeleteAny &&
        multiselect.selectedIds.isNotEmpty &&
        multiselect.selectedIds.every(deletableIds.contains);

    final appBarSliver = multiselect.isActive
        ? SliverAppBar(
            pinned: true,
            systemOverlayStyle: overlayStyle,
            leading: AppIconButton(
              icon: Icons.close,
              tooltip: multiselect.isDownloading
                  ? l10n.documentsDownloadCancel
                  : l10n.documentsSelectionClose,
              onPressed: multiselect.isDeleting
                  ? null
                  : () => ref
                        .read(documentMultiselectProvider.notifier)
                        .dismissOrCancel(),
            ),
            title: Text(
              multiselect.isDownloading
                  ? l10n.documentsDownloadingZip
                  : l10n.documentsSelectedCount(multiselect.count),
            ),
            actions: [
              AppIconButton(
                icon: allSelected ? Icons.deselect : Icons.select_all,
                tooltip: allSelected
                    ? l10n.documentsDeselectAll
                    : l10n.documentsSelectAll,
                onPressed: multiselect.isBusy || selectableIds.isEmpty
                    ? null
                    : () {
                        final controller = ref.read(
                          documentMultiselectProvider.notifier,
                        );
                        if (allSelected) {
                          controller.clear();
                        } else {
                          controller.selectAll(selectableIds);
                        }
                      },
              ),
              const DocumentBulkEditButton(),
              const DocumentMergeButton(),
              if (canDownloadZip)
                AppIconButton(
                  icon: Icons.download_outlined,
                  tooltip: l10n.documentsDownloadSelected,
                  onPressed: multiselect.isBusy
                      ? null
                      : () => _downloadSelected(context, ref),
                ),
              if (canDeleteAny)
                AppIconButton(
                  icon: Icons.delete_outline,
                  tooltip: l10n.documentsDeleteSelected,
                  onPressed: multiselect.isBusy || !allSelectedDeletable
                      ? null
                      : () => _confirmAndDeleteSelected(context, ref),
                ),
            ],
            bottom: multiselect.isBusy
                ? AppBarProgressBar(
                    value: multiselect.isDownloading
                        ? multiselect.downloadProgress
                        : null,
                  )
                : null,
          )
        : FloatingSearchSliverAppBar(
            leadingPadding:
                onLeave != null || AppShellMenu.maybeOpen(context) != null
                ? AppSpacingTokens.xs
                : AppSpacingTokens.md,
            trailingPadding: ref.watch(semanticSearchAvailableProvider)
                ? AppSpacingTokens.xs
                : AppSpacingTokens.md,
            child: Row(
              children: [
                if (onLeave != null) ...[
                  AppBackButton(onPressed: onLeave!),
                  const SizedBox(width: AppSpacingTokens.xs),
                ],
                Expanded(
                  child: DocumentsSearchHeader(showMenuButton: onLeave == null),
                ),
              ],
            ),
          );

    return PopScope(
      canPop: !multiselect.isActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && multiselect.isActive) {
          ref.read(documentMultiselectProvider.notifier).dismissOrCancel();
        }
      },
      child: AppEdgeToEdgeScaffold(
        scaffoldKey: const ValueKey('document-list'),
        // On the list pane, so beside an opened Document it sits at the
        // list's end rather than over the Document.
        floatingActionButton: multiselect.isActive
            ? null
            : const AddDocumentFab(),
        showStatusBarScrim: !multiselect.isActive,
        scrimKey: const Key('documents-status-bar-scrim'),
        body: SafeArea(
          top: false,
          child: AppRefresh(
            edgeOffset: statusBarHeight,
            enabled: !multiselect.isActive,
            onRefresh: () async {
              // A view just made in the web interface shows up too. Views
              // that fail to load leave the refreshed list as it is.
              final views = ref
                  .refresh(savedViewsProvider.future)
                  .then<void>((_) {}, onError: (Object _) {});
              await ref.read(documentListProvider.notifier).refresh();
              await views;
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                appBarSliver,
                if (recents.isNotEmpty)
                  SliverPadding(
                    padding: listPagePadding,
                    sliver: SliverToBoxAdapter(
                      child: RecentSearches(
                        kind: SearchKind.keyword,
                        queries: recents,
                        onPick: (query) => searchRecentKeywords(ref, query),
                      ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: IgnorePointer(
                      ignoring: multiselect.isActive,
                      child: Opacity(
                        opacity: multiselect.isActive
                            ? AppOpacityTokens.disabledContent
                            : 1.0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacingTokens.md,
                                AppSpacingTokens.smd,
                                AppSpacingTokens.sm,
                                AppSpacingTokens.smd,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Expanded(child: LibraryScopeBar()),
                                  const SavedViewsButton(),
                                  const DocumentViewToggleButton(),
                                  const DocumentSortButton(),
                                  AppIconButton(
                                    icon: Icons.tune,
                                    tooltip: l10n.filterOpen,
                                    // A Saved View decides the filters.
                                    onPressed: viewOpen
                                        ? null
                                        : () =>
                                              showDocumentFilterSheet(context),
                                  ),
                                ],
                              ),
                            ),
                            const ActiveFilterChips(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverIgnorePointer(
                    ignoring: multiselect.isBusy,
                    sliver: const DocumentListSliver(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Beside the list on a wide screen while no Document is open.
class _NoneOpen extends StatelessWidget {
  const _NoneOpen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: AppStateView(
          icon: Icons.description_outlined,
          title: l10n.documentsNoneOpenTitle,
          message: l10n.documentsNoneOpenBody,
        ),
      ),
    );
  }
}
