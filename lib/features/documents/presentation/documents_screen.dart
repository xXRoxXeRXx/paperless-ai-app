import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'active_filter_chips.dart';
import 'document_delete.dart';
import 'document_detail_screen.dart';
import 'document_filter_sheet.dart';
import 'document_list_controller.dart';
import 'document_list_view.dart';
import 'document_multiselect.dart';
import 'document_selection.dart';
import 'document_sort_button.dart';
import 'document_view_mode.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';

/// The Document list and the Document opened from it.
///
/// On wide screens ([AppBreakpoints.expanded]) the list and the opened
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.expanded;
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
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: AppBreakpoints.listPaneWidth, child: list),
              const VerticalDivider(width: 1),
              Expanded(child: detail ?? const _NoneOpen()),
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
            } else if (!ref.read(documentMultiselectProvider).isDeleting) {
              ref.read(documentMultiselectProvider.notifier).clear();
            }
          },
          child: Navigator(
            key: _pagesKey,
            pages: [
              MaterialPage<void>(key: _listPage, child: list),
              if (detail != null)
                MaterialPage<void>(key: _detailPage, child: detail),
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
/// header (keyword and semantic search, filters), the Library scope bar
/// and the sort button change the shared query; the list follows it.
/// In semantic mode the results replace the list, and sort and Library,
/// which the semantic search cannot apply, are hidden; a note says the
/// search covers every Library.
class _DocumentListPane extends ConsumerWidget {
  const _DocumentListPane({this.onLeave});

  /// Leaves the Documents route from a list that is the first of its own
  /// pages; null where the app bar finds back on its own.
  final VoidCallback? onLeave;

  Future<void> _confirmAndDeleteSelected(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final multiselect = ref.read(documentMultiselectProvider);
    final ids = multiselect.selectedIds.toList();
    if (ids.isEmpty || multiselect.isDeleting) return;

    final String title;
    final String body;
    if (ids.length == 1) {
      final loaded = ref.read(documentListProvider).value?.items;
      String? docTitle;
      if (loaded != null) {
        for (final item in loaded) {
          if (item.id == ids.first) {
            docTitle = item.title;
            break;
          }
        }
      }
      title = l10n.detailDeleteConfirmTitle;
      body = l10n.detailDeleteConfirmBody(docTitle ?? l10n.documentsTitle);
    } else {
      title = l10n.documentsDeleteManyConfirmTitle(ids.length);
      body = l10n.documentsDeleteManyConfirmBody(ids.length);
    }

    final confirmed = await showAppConfirmDialog(
      context,
      icon: Icons.delete_outline,
      title: title,
      body: body,
      confirmLabel: l10n.detailDelete,
    );
    if (!confirmed || !context.mounted) return;

    final controller = ref.read(documentMultiselectProvider.notifier);
    controller.setDeleting(true);
    final result = await deleteDocumentsBatch(ref, ids);
    if (!context.mounted) return;
    controller.finishDeleting(result.failed);

    final String message;
    if (result.allSucceeded) {
      message = result.deleted.length == 1
          ? l10n.detailDeleted
          : l10n.documentsDeletedMany(result.deleted.length);
    } else if (result.noneSucceeded) {
      message = result.total == 1 && result.lastError != null
          ? l10n.detailDeleteFailed(errorText(l10n, result.lastError))
          : l10n.documentsDeleteAllFailed;
    } else {
      message = l10n.documentsDeletePartialFailure(
        result.deleted.length,
        result.total,
        result.failed.length,
      );
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final brightness = theme.brightness;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: brightness,
    );
    final multiselect = ref.watch(documentMultiselectProvider);
    final caps = ref.watch(capabilitiesProvider).value;
    final loadedItems = ref.watch(
      documentListProvider.select((s) => s.value?.items),
    );

    final deletableIds = [
      if (loadedItems != null)
        for (final item in loadedItems)
          if (caps?.canDeleteDocument(libraryId: item.libraryId) ?? false)
            item.id,
    ];
    final allSelected =
        deletableIds.isNotEmpty && deletableIds.every(multiselect.isSelected);

    final appBarSliver = multiselect.isActive
        ? SliverAppBar(
            pinned: true,
            systemOverlayStyle: overlayStyle,
            leading: AppIconButton(
              icon: Icons.close,
              tooltip: l10n.documentsSelectionClose,
              onPressed: multiselect.isDeleting
                  ? null
                  : () =>
                        ref.read(documentMultiselectProvider.notifier).clear(),
            ),
            title: Text(l10n.documentsSelectedCount(multiselect.count)),
            actions: [
              AppIconButton(
                icon: allSelected ? Icons.deselect : Icons.select_all,
                tooltip: allSelected
                    ? l10n.documentsDeselectAll
                    : l10n.documentsSelectAll,
                onPressed: multiselect.isDeleting || deletableIds.isEmpty
                    ? null
                    : () {
                        final controller = ref.read(
                          documentMultiselectProvider.notifier,
                        );
                        if (allSelected) {
                          controller.clear();
                        } else {
                          controller.selectAll(deletableIds);
                        }
                      },
              ),
              AppIconButton(
                icon: Icons.delete_outline,
                tooltip: l10n.documentsDeleteSelected,
                onPressed: multiselect.isDeleting
                    ? null
                    : () => _confirmAndDeleteSelected(context, ref),
              ),
            ],
            bottom: multiselect.isDeleting
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(4),
                    child: LinearProgressIndicator(),
                  )
                : null,
          )
        : SliverAppBar(
            floating: true,
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            toolbarHeight: AppSizeTokens.searchBar + AppSpacingTokens.sm,
            systemOverlayStyle: overlayStyle,
            title: Padding(
              padding: EdgeInsets.fromLTRB(
                onLeave != null ? AppSpacingTokens.xs : AppSpacingTokens.md,
                AppSpacingTokens.sm,
                AppSpacingTokens.md,
                0,
              ),
              child: Row(
                children: [
                  if (onLeave != null) AppBackButton(onPressed: onLeave!),
                  const Expanded(child: DocumentsSearchHeader()),
                ],
              ),
            ),
          );

    return PopScope(
      canPop: !multiselect.isActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && multiselect.isActive && !multiselect.isDeleting) {
          ref.read(documentMultiselectProvider.notifier).clear();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Scaffold(
          key: const ValueKey('document-list'),
          // On the list pane, so beside an opened Document it sits at the
          // list's end rather than over the Document.
          floatingActionButton: multiselect.isActive
              ? null
              : const AddDocumentFab(),
          body: Stack(
            children: [
              SafeArea(
                top: false,
                child: AppRefresh(
                  edgeOffset: statusBarHeight,
                  enabled: !multiselect.isActive,
                  onRefresh: () =>
                      ref.read(documentListProvider.notifier).refresh(),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      appBarSliver,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      const Expanded(child: LibraryScopeBar()),
                                      const DocumentViewToggleButton(),
                                      const DocumentSortButton(),
                                      AppIconButton(
                                        icon: Icons.tune,
                                        tooltip: l10n.filterOpen,
                                        onPressed: () =>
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
                        ignoring: multiselect.isDeleting,
                        sliver: const DocumentListSliver(),
                      ),
                    ],
                  ),
                ),
              ),
              // Semi-transparent status bar scrim over scrolling content once
              // the floating app bar slides away, matching the Overview tab.
              if (statusBarHeight > 0 && !multiselect.isActive)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: statusBarHeight,
                  child: IgnorePointer(
                    child: ColoredBox(
                      key: const Key('documents-status-bar-scrim'),
                      color: theme.scaffoldBackgroundColor.withValues(
                        alpha: AppOpacityTokens.statusBarScrim,
                      ),
                    ),
                  ),
                ),
            ],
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
