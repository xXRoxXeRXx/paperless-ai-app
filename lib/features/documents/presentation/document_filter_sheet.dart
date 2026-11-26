import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_check_list_item.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_choice.dart';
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

/// Filters for the Document list: tags (any, all, none), correspondent,
/// document type and date ranges. Options come from the metadata of the
/// chosen Library (with every Library, each names its own), their counts
/// from the facets of the current query.
class DocumentFilterSheet extends ConsumerStatefulWidget {
  const DocumentFilterSheet({super.key, this.scroll});

  final ScrollController? scroll;

  @override
  ConsumerState<DocumentFilterSheet> createState() =>
      _DocumentFilterSheetState();
}

class _DocumentFilterSheetState extends ConsumerState<DocumentFilterSheet> {
  /// The tag match while no tag is picked yet.
  TagMatch _tagMatch = TagMatch.any;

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
      initial: from == null || to == null
          ? null
          : DateTimeRange(start: from, end: to),
    );
    if (picked == null || !mounted) return;
    _update((q) => apply(q, DayRange(from: picked.start, to: picked.end)));
  }

  String _rangeText(AppLocalizations l10n, DayRange range) =>
      range.isAny ? l10n.filterAnyTime : formatDayRange(context, range);

  /// One checkable row per option: its name, its Library when several are
  /// shown, and its count from [facetCount].
  List<Widget> _optionItems(
    FilterOptions options, {
    required List<int> picked,
    required int? Function(int id)? facetCount,
    required DocumentQuery Function(DocumentQuery q, int id, bool checked)
    toggle,
  }) => [
    for (final item in options.items)
      AppCheckListItem(
        title: item.name,
        subtitle: options.libraryOf(item),
        trailingText: options
            .countFor(item, facetCount?.call(item.id))
            ?.toString(),
        checked: picked.contains(item.id),
        onChanged: (checked) => _update((q) => toggle(q, item.id, checked)),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(documentQueryProvider);
    final (:tags, :correspondents, :documentTypes) = ref.watch(
      documentFilterOptionsProvider,
    );
    final facets = ref.watch(documentFacetsProvider).value;
    final tagMatch = query.tags.isEmpty ? _tagMatch : query.tags.match;

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.md,
            ),
            children: [
              Text(
                l10n.filterTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              AppSectionHeading(l10n.filterTags),
              AppSegmentedChoice<TagMatch>(
                options: [
                  AppChoiceOption(
                    value: TagMatch.any,
                    label: l10n.filterTagMatchAny,
                  ),
                  AppChoiceOption(
                    value: TagMatch.all,
                    label: l10n.filterTagMatchAll,
                  ),
                  AppChoiceOption(
                    value: TagMatch.none,
                    label: l10n.filterTagMatchNone,
                  ),
                ],
                selected: tagMatch,
                onChanged: (match) {
                  setState(() => _tagMatch = match);
                  _update((q) => q.copyWith(tags: q.tags.matching(match)));
                },
              ),
              const SizedBox(height: AppSpacingTokens.sm),
              ..._optionItems(
                tags,
                picked: query.tags.ids,
                facetCount: facets?.tagCount,
                toggle: (q, id, checked) => q.copyWith(
                  tags: q.tags.matching(tagMatch).toggled(id, picked: checked),
                ),
              ),
              AppSectionHeading(l10n.filterCorrespondent),
              ..._optionItems(
                correspondents,
                picked: query.correspondentIds,
                facetCount: facets?.correspondentCount,
                toggle: (q, id, checked) => q.copyWith(
                  correspondentIds: toggleId(
                    q.correspondentIds,
                    id,
                    picked: checked,
                  ),
                ),
              ),
              AppSectionHeading(l10n.filterDocumentType),
              ..._optionItems(
                documentTypes,
                picked: query.documentTypeIds,
                facetCount: facets?.documentTypeCount,
                toggle: (q, id, checked) => q.copyWith(
                  documentTypeIds: toggleId(
                    q.documentTypeIds,
                    id,
                    picked: checked,
                  ),
                ),
              ),
              AppSectionHeading(l10n.filterDates),
              AppListItem(
                title: l10n.filterCreated,
                subtitle: _rangeText(l10n, query.created),
                leadingIcon: Icons.event,
                inset: false,
                onTap: () => _pickRange(
                  query.created,
                  (q, range) => q.copyWith(created: range),
                ),
              ),
              AppListItem(
                title: l10n.filterAdded,
                subtitle: _rangeText(l10n, query.added),
                leadingIcon: Icons.add_circle_outline,
                inset: false,
                onTap: () => _pickRange(
                  query.added,
                  (q, range) => q.copyWith(added: range),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacingTokens.md),
          child: SizedBox(
            width: double.infinity,
            child: AppButton(
              label: l10n.filterDone,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ],
    );
  }
}
