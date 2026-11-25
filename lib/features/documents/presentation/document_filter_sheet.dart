import 'package:flutter/material.dart';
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
import '../data/document_metadata.dart';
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
    DateTime? from,
    DateTime? to,
    DocumentQuery Function(DocumentQuery q, DateTimeRange range) apply,
  ) async {
    final range = await showAppDateRangePicker(
      context,
      initial: from == null || to == null
          ? null
          : DateTimeRange(start: from, end: to),
    );
    if (range == null || !mounted) return;
    _update((q) => apply(q, range));
  }

  String _rangeText(AppLocalizations l10n, DateTime? from, DateTime? to) =>
      from == null && to == null
      ? l10n.filterAnyTime
      : formatDayRange(context, from, to);

  /// [ids] with [id] added or removed.
  static List<int> _toggle(List<int> ids, int id, bool add) => [
    for (final other in ids)
      if (other != id) other,
    if (add) id,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(documentQueryProvider);
    final metadata =
        (ref.watch(documentMetadataProvider).value ?? DocumentMetadata.empty)
            .inLibrary(query.libraryId);
    final libraryNames = ref.watch(libraryNamesProvider);
    final tags = FilterOptions(metadata.tags, libraryNames: libraryNames);
    final correspondents = FilterOptions(
      metadata.correspondents,
      libraryNames: libraryNames,
    );
    final documentTypes = FilterOptions(
      metadata.documentTypes,
      libraryNames: libraryNames,
    );
    final facets = ref.watch(documentFacetsProvider).value;
    final tagMatch = query.tagMatch ?? _tagMatch;
    final pickedTags = query.pickedTags;

    String? count(int? value) => value?.toString();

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
                  _update((q) => q.withTags(q.pickedTags, match));
                },
              ),
              const SizedBox(height: AppSpacingTokens.sm),
              for (final tag in tags.items)
                AppCheckListItem(
                  title: tag.name,
                  subtitle: tags.libraryOf(tag),
                  trailingText: count(
                    tags.countFor(tag, facets?.tagCount(tag.id)),
                  ),
                  checked: pickedTags.contains(tag.id),
                  onChanged: (checked) => _update(
                    (q) => q.withTags([
                      for (final id in q.pickedTags)
                        if (id != tag.id) id,
                      if (checked) tag.id,
                    ], tagMatch),
                  ),
                ),
              AppSectionHeading(l10n.filterCorrespondent),
              for (final item in correspondents.items)
                AppCheckListItem(
                  title: item.name,
                  subtitle: correspondents.libraryOf(item),
                  trailingText: count(
                    correspondents.countFor(
                      item,
                      facets?.correspondentCount(item.id),
                    ),
                  ),
                  checked: query.correspondentIds.contains(item.id),
                  onChanged: (checked) => _update(
                    (q) => q.copyWith(
                      correspondentIds: _toggle(
                        q.correspondentIds,
                        item.id,
                        checked,
                      ),
                    ),
                  ),
                ),
              AppSectionHeading(l10n.filterDocumentType),
              for (final item in documentTypes.items)
                AppCheckListItem(
                  title: item.name,
                  subtitle: documentTypes.libraryOf(item),
                  trailingText: count(
                    documentTypes.countFor(
                      item,
                      facets?.documentTypeCount(item.id),
                    ),
                  ),
                  checked: query.documentTypeIds.contains(item.id),
                  onChanged: (checked) => _update(
                    (q) => q.copyWith(
                      documentTypeIds: _toggle(
                        q.documentTypeIds,
                        item.id,
                        checked,
                      ),
                    ),
                  ),
                ),
              AppSectionHeading(l10n.filterDates),
              AppListItem(
                title: l10n.filterCreated,
                subtitle: _rangeText(l10n, query.createdFrom, query.createdTo),
                leadingIcon: Icons.event,
                inset: false,
                onTap: () => _pickRange(
                  query.createdFrom,
                  query.createdTo,
                  (q, range) => q.copyWith(
                    createdFrom: range.start,
                    createdTo: range.end,
                  ),
                ),
              ),
              AppListItem(
                title: l10n.filterAdded,
                subtitle: _rangeText(l10n, query.addedFrom, query.addedTo),
                leadingIcon: Icons.add_circle_outline,
                inset: false,
                onTap: () => _pickRange(
                  query.addedFrom,
                  query.addedTo,
                  (q, range) =>
                      q.copyWith(addedFrom: range.start, addedTo: range.end),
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
