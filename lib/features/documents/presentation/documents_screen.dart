import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_back_button.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'document_detail_screen.dart';
import 'document_list_view.dart';
import 'document_selection.dart';
import 'document_sort_button.dart';
import 'document_view_mode.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';
import 'semantic_results_view.dart';
import 'semantic_search_controller.dart';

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
          // System back closes the opened Document, not the list.
          enabled: detail != null,
          onPopWithResult: (_) => _pagesKey.currentState?.maybePop(),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final semantic = ref.watch(searchModeProvider) == SearchMode.semantic;
    return Scaffold(
      key: const ValueKey('document-list'),
      appBar: AppBar(
        leading: switch (onLeave) {
          null => null,
          final leave => AppBackButton(onPressed: leave),
        },
        title: Text(l10n.documentsTitle),
        actions: [
          if (!semantic) const DocumentViewToggleButton(),
          if (!semantic) const DocumentSortButton(),
        ],
      ),
      // On the list pane, so beside an opened Document it sits at the
      // list's end rather than over the Document.
      floatingActionButton: const AddDocumentFab(),
      body: SafeArea(
        child: Column(
          children: [
            const DocumentsSearchHeader(),
            if (semantic)
              const SemanticLibraryNote()
            else
              const LibraryScopeBar(),
            Expanded(
              child: semantic
                  ? const SemanticResultsView()
                  : const DocumentListView(),
            ),
          ],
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
