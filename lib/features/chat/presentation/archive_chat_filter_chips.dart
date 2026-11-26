import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_input_chip.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document_query.dart';
import '../../documents/presentation/document_filters.dart';
import '../data/chat_filters.dart';
import 'archive_chat_filters.dart';

/// The active Archive Chat filters as chips; removing one drops only that
/// filter, from the next question on.
class ArchiveChatFilterChips extends ConsumerWidget {
  const ArchiveChatFilterChips({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final filters = ref.watch(archiveChatFiltersProvider);
    final correspondent = filters.correspondent;
    final documentType = filters.documentType;
    final chips = <(String, ChatFilters Function(ChatFilters f))>[
      if (correspondent != null)
        (
          l10n.filterChipCorrespondent(correspondent),
          (f) => f.copyWith(correspondent: null),
        ),
      if (documentType != null)
        (
          l10n.filterChipDocumentType(documentType),
          (f) => f.copyWith(documentType: null),
        ),
      if (!filters.created.isAny)
        (
          l10n.filterChipCreated(formatDayRange(context, filters.created)),
          (f) => f.copyWith(created: DayRange.any),
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: AppSpacingTokens.xxl,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.md),
        children: [
          for (final (label, remove) in chips)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacingTokens.sm),
              child: AppInputChip(
                label: label,
                removeTooltip: l10n.filterRemove,
                onRemoved: () => ref
                    .read(archiveChatFiltersProvider.notifier)
                    .update(remove),
              ),
            ),
        ],
      ),
    );
  }
}
