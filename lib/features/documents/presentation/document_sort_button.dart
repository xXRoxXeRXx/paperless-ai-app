import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_menu_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_query.dart';
import 'document_list_controller.dart';
import 'saved_views_controller.dart';

/// Sort menu of the Document list: created, added or title, both ways.
/// Disabled while a Saved View is open, since the view decides the order.
class DocumentSortButton extends ConsumerWidget {
  const DocumentSortButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(documentQueryProvider.select((q) => q.sort));
    final viewOpen = ref.watch(openSavedViewProvider) != null;
    AppMenuOption<DocumentSort> option(
      DocumentSortField field, {
      required bool descending,
      required String label,
    }) => AppMenuOption(
      value: DocumentSort(field, descending: descending),
      label: label,
    );

    return AppMenuButton<DocumentSort>(
      icon: Icons.sort,
      tooltip: l10n.documentsSort,
      selected: selected,
      enabled: !viewOpen,
      onSelected: ref.read(documentQueryProvider.notifier).setSort,
      options: [
        option(
          DocumentSortField.created,
          descending: true,
          label: l10n.documentsSortCreatedNewest,
        ),
        option(
          DocumentSortField.created,
          descending: false,
          label: l10n.documentsSortCreatedOldest,
        ),
        option(
          DocumentSortField.added,
          descending: true,
          label: l10n.documentsSortAddedNewest,
        ),
        option(
          DocumentSortField.added,
          descending: false,
          label: l10n.documentsSortAddedOldest,
        ),
        option(
          DocumentSortField.title,
          descending: false,
          label: l10n.documentsSortTitleAscending,
        ),
        option(
          DocumentSortField.title,
          descending: true,
          label: l10n.documentsSortTitleDescending,
        ),
      ],
    );
  }
}
