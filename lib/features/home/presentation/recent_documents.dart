import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document.dart';
import '../../documents/data/document_query.dart';
import '../../documents/data/documents_repository.dart';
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
    return OverviewPreview(
      title: l10n.homeRecentDocuments,
      onSeeAll: () => context.go(AppRoutes.documents),
      child: switch (documents) {
        AsyncValue(value: final rows?) when rows.isEmpty => OverviewPreviewNote(
          l10n.homeRecentDocumentsEmpty,
        ),
        AsyncValue(value: final rows?) => AppCard(
          padded: false,
          child: Column(
            children: [for (final row in rows) _RecentDocument(row: row)],
          ),
        ),
        AsyncValue(hasError: true) => OverviewPreviewNote(
          l10n.homeRecentDocumentsFailed,
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(recentDocumentsProvider),
        ),
        _ => const Padding(
          padding: EdgeInsets.all(AppSpacingTokens.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
      },
    );
  }
}

class _RecentDocument extends StatelessWidget {
  const _RecentDocument({required this.row});

  final DocumentRow row;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = row.added ?? row.created;
    return AppListItem(
      leadingIcon: Icons.description_outlined,
      title: row.title,
      subtitle: date == null
          ? null
          : DateFormat.yMMMd(locale).format(date.toLocal()),
      trailingIcon: Icons.chevron_right,
      onTap: () => context.push(AppRoutes.documentDetail(row.id)),
    );
  }
}
