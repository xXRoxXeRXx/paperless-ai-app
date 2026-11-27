import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_thumbnail.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document.dart';
import '../../documents/data/document_query.dart';
import '../../documents/data/documents_repository.dart';
import '../../documents/presentation/document_list_controller.dart';
import 'overview_preview.dart';

/// How many Documents the Overview previews.
const recentDocumentCount = 3;

/// The most recently added Documents, newest first, for the Overview.
/// Independent of the sort and filters of the Documents tab. Empty while
/// disconnected.
final recentDocumentsProvider = FutureProvider<List<DocumentRow>>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return const [];
  final page = await repository.fetchPage(
    const DocumentQuery(
      sort: DocumentSort(DocumentSortField.added, descending: true),
    ),
    limit: recentDocumentCount,
  );
  return page.items.take(recentDocumentCount).toList();
}, retry: (_, _) => null);

/// The latest Documents on the Overview; tapping one opens Document
/// Detail. Shown only when the API Key may read Documents.
class RecentDocuments extends ConsumerWidget {
  const RecentDocuments({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final documents = ref.watch(recentDocumentsProvider);
    return OverviewPreview<DocumentRow>(
      title: l10n.homeRecentDocuments,
      onSeeAll: () => context.go(AppRoutes.documents),
      items: documents,
      itemBuilder: (context, row) => _RecentDocument(row: row),
      emptyText: l10n.homeRecentDocumentsEmpty,
      failedText: l10n.homeRecentDocumentsFailed,
      onRetry: () => ref.invalidate(recentDocumentsProvider),
    );
  }
}

/// One recent Document, kept compact: its thumbnail, title and the day it
/// was added.
class _RecentDocument extends ConsumerWidget {
  const _RecentDocument({required this.row});

  final DocumentRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final thumbnail = ref.watch(documentThumbnailProvider(row.id)).value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = row.added ?? row.created;
    return AppListItem(
      leading: AppThumbnail(bytes: thumbnail),
      title: row.title,
      subtitle: date == null
          ? null
          : DateFormat.yMMMd(locale).format(date.toLocal()),
      trailingIcon: Icons.chevron_right,
      onTap: () => context.push(AppRoutes.documentDetail(row.id)),
    );
  }
}
