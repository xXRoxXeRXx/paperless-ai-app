import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_input_chip.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_metadata.dart';
import '../data/document_query.dart';
import 'document_filters.dart';
import 'document_list_controller.dart';

/// The active filters as chips; removing one drops only that filter.
class ActiveFilterChips extends ConsumerWidget {
  const ActiveFilterChips({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final query = ref.watch(documentQueryProvider);
    final metadata =
        (ref.watch(documentMetadataProvider).value ?? DocumentMetadata.empty)
            .inLibrary(query.libraryId);
    final libraryNames = ref.watch(libraryNamesProvider);
    final chips = _chips(
      context,
      l10n,
      query,
      tags: FilterOptions(metadata.tags, libraryNames: libraryNames),
      correspondents: FilterOptions(
        metadata.correspondents,
        libraryNames: libraryNames,
      ),
      documentTypes: FilterOptions(
        metadata.documentTypes,
        libraryNames: libraryNames,
      ),
    );
    if (chips.isEmpty) return const SizedBox.shrink();

    void update(DocumentQuery Function(DocumentQuery q) change) =>
        ref.read(documentQueryProvider.notifier).update(change);

    return SizedBox(
      height: AppSpacingTokens.xxl,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.md),
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacingTokens.sm),
              child: AppInputChip(
                label: chip.label,
                removeTooltip: l10n.filterRemove,
                onRemoved: () => update(chip.remove),
              ),
            ),
        ],
      ),
    );
  }

  static List<_Chip> _chips(
    BuildContext context,
    AppLocalizations l10n,
    DocumentQuery query, {
    required FilterOptions tags,
    required FilterOptions correspondents,
    required FilterOptions documentTypes,
  }) {
    final match = query.tagMatch;
    return [
      if (match != null)
        for (final id in query.pickedTags)
          _Chip(
            switch (match) {
              TagMatch.any => l10n.filterChipTagAny(tags.label(id)),
              TagMatch.all => l10n.filterChipTagAll(tags.label(id)),
              TagMatch.none => l10n.filterChipTagNone(tags.label(id)),
            },
            (q) => q.withTags([
              for (final t in q.pickedTags)
                if (t != id) t,
            ], match),
          ),
      for (final id in query.correspondentIds)
        _Chip(
          l10n.filterChipCorrespondent(correspondents.label(id)),
          (q) => q.copyWith(correspondentIds: _without(q.correspondentIds, id)),
        ),
      for (final id in query.documentTypeIds)
        _Chip(
          l10n.filterChipDocumentType(documentTypes.label(id)),
          (q) => q.copyWith(documentTypeIds: _without(q.documentTypeIds, id)),
        ),
      if (query.createdFrom != null || query.createdTo != null)
        _Chip(
          l10n.filterChipCreated(
            formatDayRange(context, query.createdFrom, query.createdTo),
          ),
          (q) => q.copyWith(createdFrom: null, createdTo: null),
        ),
      if (query.addedFrom != null || query.addedTo != null)
        _Chip(
          l10n.filterChipAdded(
            formatDayRange(context, query.addedFrom, query.addedTo),
          ),
          (q) => q.copyWith(addedFrom: null, addedTo: null),
        ),
    ];
  }

  static List<int> _without(List<int> ids, int id) => [
    for (final other in ids)
      if (other != id) other,
  ];
}

class _Chip {
  const _Chip(this.label, this.remove);

  final String label;
  final DocumentQuery Function(DocumentQuery query) remove;
}
