import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document.dart';
import '../../documents/data/document_query.dart';
import '../../documents/data/documents_repository.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../documents/presentation/document_row.dart';
import 'overview_preview.dart';

/// How many Documents the Overview previews.
const recentDocumentCount = 3;

/// The first page of most recently added Documents, newest first, for the
/// Overview (shared between [recentDocumentsProvider] and the total count in
/// the archive stats strip). Empty while disconnected.
final recentDocumentsPageProvider = FutureProvider<CursorPage<DocumentRow>>((
  ref,
) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return const CursorPage(items: []);
  return repository.fetchPage(
    const DocumentQuery(
      sort: DocumentSort(DocumentSortField.added, descending: true),
    ),
    limit: recentDocumentCount,
  );
}, retry: (_, _) => null);

/// The most recently added Documents, newest first, for the Overview.
/// Independent of the sort and filters of the Documents tab. Empty while
/// disconnected.
final recentDocumentsProvider = FutureProvider<List<DocumentRow>>((ref) async {
  final page = await ref.watch(recentDocumentsPageProvider.future);
  return page.items.take(recentDocumentCount).toList();
}, retry: (_, _) => null);

/// The latest Documents on the Overview; tapping one opens Document
/// Detail. Shown only when the API Key may read Documents.
class RecentDocuments extends ConsumerWidget {
  const RecentDocuments({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final documents = ref.watch(documentNamesPendingProvider)
        ? const AsyncLoading<List<DocumentRow>>()
        : ref.watch(recentDocumentsProvider);
    return OverviewPreview<DocumentRow>(
      title: l10n.homeRecentDocuments,
      onSeeAll: () => context.go(AppRoutes.documents),
      items: documents,
      itemBuilder: (context, row) => _RecentDocument(row: row),
      emptyText: l10n.homeRecentDocumentsEmpty,
      failedText: l10n.homeRecentDocumentsFailed,
      onRetry: () => ref.invalidate(recentDocumentsPageProvider),
    );
  }
}

/// One recent Document, as the Documents list shows it: thumbnail,
/// correspondent, title, date and tag names. A tap opens Document Detail.
class _RecentDocument extends StatelessWidget {
  const _RecentDocument({required this.row});

  final DocumentRow row;

  @override
  Widget build(BuildContext context) => DocumentListRow.fromRow(
    row: row,
    onTap: () => context.push(AppRoutes.documentDetail(row.id)),
  );
}
