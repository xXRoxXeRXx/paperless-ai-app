import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/day_range.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_filter_sheet.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/date_format.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_filters.dart';
import 'archive_chat_filters.dart';

/// Opens the Archive Chat filter sheet. Every change applies to the next
/// question at once.
Future<void> showArchiveChatFilterSheet(BuildContext context) =>
    showAppBottomSheet(
      context,
      builder: (context, scroll) => ArchiveChatFilterSheet(scroll: scroll),
    );

/// Filters for the Archive Chat (an [AppFilterSheet], built like the
/// Documents filters): one correspondent, one document type, then a range
/// of creation days. Correspondents and document types are the valid
/// filter values of the Instance, so nothing can be picked that the
/// Instance would not match. There are no tags: the Instance cannot narrow
/// a question by tags (`POST /api/rag/chat` filters only by dates,
/// correspondent and document type).
class ArchiveChatFilterSheet extends ConsumerWidget {
  const ArchiveChatFilterSheet({super.key, this.scroll});

  final ScrollController? scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final filters = ref.watch(archiveChatFiltersProvider);
    final options = ref.watch(archiveChatFilterOptionsProvider);
    void update(ChatFilters Function(ChatFilters f) change) =>
        ref.read(archiveChatFiltersProvider.notifier).update(change);

    Future<void> pickRange() async {
      final from = filters.created.from;
      final to = filters.created.to;
      final picked = await showAppDateRangePicker(
        context,
        now: ref.read(nowProvider)(),
        initial: from == null || to == null
            ? null
            : DateTimeRange(start: from, end: to),
      );
      if (picked == null) return;
      update(
        (f) => f.copyWith(
          created: DayRange(from: picked.start, to: picked.end),
        ),
      );
    }

    // One option per value; picking one replaces the previous choice,
    // because the Instance filters by a single value.
    List<AppFilterOption> choices(
      List<String> values,
      String? picked,
      ChatFilters Function(ChatFilters f, String? value) apply,
    ) => [
      for (final value in values)
        AppFilterOption(
          name: value,
          checked: value == picked,
          onChanged: (checked) =>
              update((f) => apply(f, checked ? value : null)),
        ),
    ];

    final values = options.value ?? const ChatFilterOptions();
    return AppFilterSheet(
      scroll: scroll,
      categories: const [
        FilterCategory.correspondent,
        FilterCategory.documentType,
        FilterCategory.dates,
      ],
      optionsOf: (category) => switch (category) {
        FilterCategory.correspondent => choices(
          values.correspondents,
          filters.correspondent,
          (f, v) => f.copyWith(correspondent: v),
        ),
        FilterCategory.documentType => choices(
          values.documentTypes,
          filters.documentType,
          (f, v) => f.copyWith(documentType: v),
        ),
        FilterCategory.tags ||
        FilterCategory.storagePath ||
        FilterCategory.dates => const [],
      },
      emptyText: l10n.chatFilterNoOptions,
      placeholder: switch (options) {
        AsyncData() => null,
        AsyncError(:final error) => AppStateView.error(
          title: l10n.chatFilterOptionsFailed,
          message: errorText(l10n, error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(archiveChatFilterOptionsProvider),
        ),
        _ => const Padding(
          padding: EdgeInsets.all(AppSpacingTokens.lg),
          child: AppStateView.loading(),
        ),
      },
      dateRows: [
        AppListItem(
          title: l10n.filterCreated,
          subtitle: filters.created.isAny
              ? l10n.filterAnyTime
              : formatDayRange(context, filters.created),
          leading: const AppListLeading.icon(Icons.event),
          onTap: pickRange,
        ),
      ],
    );
  }
}
