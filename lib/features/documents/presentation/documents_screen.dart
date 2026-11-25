import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import 'document_list_view.dart';
import 'document_sort_button.dart';
import 'documents_search_header.dart';
import 'library_scope_bar.dart';

/// The Document list with its controls.
///
/// Built from slots so each control lives in its own file: the search
/// header (keyword and semantic search, filters), the Library scope bar
/// and the sort button change the shared query; the list follows it.
class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.documentsTitle),
        actions: const [DocumentSortButton()],
      ),
      body: const SafeArea(
        child: Column(
          children: [
            DocumentsSearchHeader(),
            LibraryScopeBar(),
            Expanded(child: DocumentListView()),
          ],
        ),
      ),
    );
  }
}
