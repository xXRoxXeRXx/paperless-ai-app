import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import 'document_list_view.dart';
import 'document_sort_button.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';
import 'semantic_results_view.dart';
import 'semantic_search_controller.dart';

/// The Document list with its controls.
///
/// Built from slots so each control lives in its own file: the search
/// header (keyword and semantic search, filters), the Library scope bar
/// and the sort button change the shared query; the list follows it.
/// In semantic mode the results replace the list, and sort and Library,
/// which the semantic search cannot apply, are hidden; a note says the
/// search covers every Library.
class DocumentsScreen extends ConsumerWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final semantic = ref.watch(searchModeProvider) == SearchMode.semantic;
    return Scaffold(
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
