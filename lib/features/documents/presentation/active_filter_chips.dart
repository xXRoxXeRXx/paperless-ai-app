import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_input_chip.dart';
import '../../../core/widgets/date_format.dart';
import '../../../l10n/generated/app_localizations.dart';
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
    final chips = _chips(
      context,
      l10n,
      query,
      ref.watch(documentFilterOptionsProvider),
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
    DocumentQuery query,
    DocumentFilterOptions options,
  ) {
    final (:tags, :correspondents, :documentTypes, :storagePaths) = options;
    return [
      for (final id in query.tags.ids)
        _Chip(
          l10n.filterChipTagAny(tags.label(id)),
          (q) => q.copyWith(tags: q.tags.toggled(id, picked: false)),
        ),
      for (final id in query.correspondentIds)
        _Chip(
          l10n.filterChipCorrespondent(correspondents.label(id)),
          (q) => q.copyWith(
            correspondentIds: toggleId(q.correspondentIds, id, picked: false),
          ),
        ),
      for (final id in query.documentTypeIds)
        _Chip(
          l10n.filterChipDocumentType(documentTypes.label(id)),
          (q) => q.copyWith(
            documentTypeIds: toggleId(q.documentTypeIds, id, picked: false),
          ),
        ),
      for (final id in query.storagePathIds)
        _Chip(
          l10n.filterChipStoragePath(storagePaths.label(id)),
          (q) => q.copyWith(
            storagePathIds: toggleId(q.storagePathIds, id, picked: false),
          ),
        ),
      if (!query.created.isAny)
        _Chip(
          l10n.filterChipCreated(formatDayRange(context, query.created)),
          (q) => q.copyWith(created: DayRange.any),
        ),
      if (!query.added.isAny)
        _Chip(
          l10n.filterChipAdded(formatDayRange(context, query.added)),
          (q) => q.copyWith(added: DayRange.any),
        ),
    ];
  }
}

class _Chip {
  const _Chip(this.label, this.remove);

  final String label;
  final DocumentQuery Function(DocumentQuery query) remove;
}
