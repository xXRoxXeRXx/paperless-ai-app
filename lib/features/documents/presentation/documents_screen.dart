import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_detail_screen.dart';
import 'document_list_view.dart';
import 'document_selection.dart';
import 'document_sort_button.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';
import 'semantic_results_view.dart';
import 'semantic_search_controller.dart';

/// The Document list and the Document opened from it.
///
/// On wide screens ([AppBreakpoints.expanded]) the list and the opened
/// Document sit side by side; on narrow ones the opened Document takes the
/// list's place and back returns to the list. The opened Document is the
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

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(documentSelectionProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.expanded;
        final list = KeyedSubtree(
          key: _listKey,
          child: const _DocumentListPane(),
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
        return PopScope(
          // Back from the opened Document returns to the list.
          canPop: detail == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) ref.read(documentSelectionProvider.notifier).close();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: detail != null,
                child: TickerMode(enabled: detail == null, child: list),
              ),
              ?detail,
            ],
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
  const _DocumentListPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final semantic = ref.watch(searchModeProvider) == SearchMode.semantic;
    return Scaffold(
      key: const ValueKey('document-list'),
      appBar: AppBar(
        title: Text(l10n.documentsTitle),
        actions: [if (!semantic) const DocumentSortButton()],
      ),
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
