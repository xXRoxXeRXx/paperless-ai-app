import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_filter_sheet.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/date_format.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_query.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';

/// Opens the filter sheet. Every change applies to the list at once.
Future<void> showDocumentFilterSheet(BuildContext context) =>
    showAppBottomSheet(
      context,
      builder: (context, scroll) => DocumentFilterSheet(scroll: scroll),
    );

/// Filters for the Document list (an [AppFilterSheet]): tags,
/// correspondent, document type and (where the Instance has any) storage
/// path, then the Created and Added date ranges. Paperless-AI filters by
/// one storage path: picking one there replaces the other. Storage paths
/// show no count. Options come from the metadata of the chosen Library (with
/// every Library, each names its own), their counts from the facets of the
/// current query. Picked tags keep the query's tag match (any, unless set
/// otherwise).
class DocumentFilterSheet extends ConsumerStatefulWidget {
  const DocumentFilterSheet({super.key, this.scroll});

  final ScrollController? scroll;

  @override
  ConsumerState<DocumentFilterSheet> createState() =>
      _DocumentFilterSheetState();
}

class _DocumentFilterSheetState extends ConsumerState<DocumentFilterSheet> {
  void _update(DocumentQuery Function(DocumentQuery q) change) =>
      ref.read(documentQueryProvider.notifier).update(change);

  Future<void> _pickRange(
    DayRange current,
    DocumentQuery Function(DocumentQuery q, DayRange range) apply,
  ) async {
    final from = current.from;
    final to = current.to;
    final picked = await showAppDateRangePicker(
      context,
      now: ref.read(nowProvider)(),
      initial: from == null || to == null
          ? null
          : DateTimeRange(start: from, end: to),
    );
    if (picked == null || !mounted) return;
    _update((q) => apply(q, DayRange(from: picked.start, to: picked.end)));
  }

  String _rangeText(AppLocalizations l10n, DayRange range) =>
      range.isAny ? l10n.filterAnyTime : formatDayRange(context, range);

  /// One option per item: its name, its Library when several are shown,
  /// and its count from [facetCount] (prefixed with `~` when [approximate]).
  List<AppFilterOption> _options(
    FilterOptions options, {
    required List<int> picked,
    int? Function(int id)? facetCount,
    bool approximate = false,
    required DocumentQuery Function(DocumentQuery q, int id, bool checked)
    toggle,
  }) => [
    for (final item in options.items)
      AppFilterOption(
        name: item.name,
        subtitle: options.libraryOf(item),
        trailingText: switch (options.countFor(
          item,
          facetCount?.call(item.id),
        )) {
          final count? => '${approximate ? '~' : ''}$count',
          null => null,
        },
        checked: picked.contains(item.id),
        onChanged: (checked) => _update((q) => toggle(q, item.id, checked)),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(documentQueryProvider);
    final (:tags, :correspondents, :documentTypes, :storagePaths) = ref.watch(
      documentFilterOptionsProvider,
    );
    final manyStoragePaths =
        ref.watch(capabilitiesProvider).current?.filtersManyStoragePaths ??
        true;
    final facets = ref.watch(documentFacetsProvider).value;
    final approximate = facets?.approximate ?? false;

    return AppFilterSheet(
      scroll: widget.scroll,
      categories: [
        FilterCategory.tags,
        FilterCategory.correspondent,
        FilterCategory.documentType,
        if (storagePaths.items.isNotEmpty) FilterCategory.storagePath,
        FilterCategory.dates,
      ],
      optionsOf: (category) => switch (category) {
        FilterCategory.tags => _options(
          tags,
          picked: query.tags.ids,
          facetCount: facets?.tagCount,
          approximate: approximate,
          toggle: (q, id, checked) =>
              q.copyWith(tags: q.tags.toggled(id, picked: checked)),
        ),
        FilterCategory.correspondent => _options(
          correspondents,
          picked: query.correspondentIds,
          facetCount: facets?.correspondentCount,
          approximate: approximate,
          toggle: (q, id, checked) => q.copyWith(
            correspondentIds: toggleId(q.correspondentIds, id, picked: checked),
          ),
        ),
        FilterCategory.documentType => _options(
          documentTypes,
          picked: query.documentTypeIds,
          facetCount: facets?.documentTypeCount,
          approximate: approximate,
          toggle: (q, id, checked) => q.copyWith(
            documentTypeIds: toggleId(q.documentTypeIds, id, picked: checked),
          ),
        ),
        FilterCategory.storagePath => _options(
          storagePaths,
          picked: query.storagePathIds,
          toggle: (q, id, checked) => q.copyWith(
            storagePathIds: manyStoragePaths
                ? toggleId(q.storagePathIds, id, picked: checked)
                : [if (checked) id],
          ),
        ),
        FilterCategory.dates => const [],
      },
      dateRows: [
        AppListItem(
          title: l10n.filterCreated,
          subtitle: _rangeText(l10n, query.created),
          leading: const AppListLeading.icon(Icons.event),
          onTap: () => _pickRange(
            query.created,
            (q, range) => q.copyWith(created: range),
          ),
        ),
        AppListItem(
          title: l10n.filterAdded,
          subtitle: _rangeText(l10n, query.added),
          leading: const AppListLeading.icon(Icons.add_circle_outline),
          onTap: () =>
              _pickRange(query.added, (q, range) => q.copyWith(added: range)),
        ),
      ],
    );
  }
}
