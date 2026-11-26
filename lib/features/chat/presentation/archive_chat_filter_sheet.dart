import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_check_list_item.dart';
import '../../../core/widgets/app_date_range_picker.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/data/document_query.dart';
import '../../documents/presentation/document_filters.dart';
import '../data/chat_filters.dart';
import 'archive_chat_filters.dart';

/// Opens the Archive Chat filter sheet. Every change applies to the next
/// question at once.
Future<void> showArchiveChatFilterSheet(BuildContext context) =>
    showAppBottomSheet(
      context,
      builder: (context, scroll) => ArchiveChatFilterSheet(scroll: scroll),
    );

/// Filters for the Archive Chat: one correspondent, one document type and
/// a range of creation days. Correspondents and document types are the
/// valid filter values of the Instance, so nothing can be picked that the
/// Instance would not match.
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

    // One row per value; picking one replaces the previous choice, because
    // the Instance filters by a single value.
    List<Widget> choices(
      List<String> values,
      String? picked,
      ChatFilters Function(ChatFilters f, String? value) apply,
    ) => [
      if (values.isEmpty)
        AppListItem(title: l10n.chatFilterNoOptions, inset: false),
      for (final value in values)
        AppCheckListItem(
          title: value,
          checked: value == picked,
          onChanged: (checked) =>
              update((f) => apply(f, checked ? value : null)),
        ),
    ];

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.md,
            ),
            children: [
              Text(
                l10n.filterTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              ...switch (options) {
                AsyncData(:final value) => [
                  AppSectionHeading(l10n.filterCorrespondent),
                  ...choices(
                    value.correspondents,
                    filters.correspondent,
                    (f, v) => f.copyWith(correspondent: v),
                  ),
                  AppSectionHeading(l10n.filterDocumentType),
                  ...choices(
                    value.documentTypes,
                    filters.documentType,
                    (f, v) => f.copyWith(documentType: v),
                  ),
                ],
                AsyncError(:final error) => [
                  AppStateView.error(
                    title: l10n.chatFilterOptionsFailed,
                    message: errorText(l10n, error),
                    actionLabel: l10n.documentsTryAgain,
                    onAction: () =>
                        ref.invalidate(archiveChatFilterOptionsProvider),
                  ),
                ],
                _ => [
                  const Padding(
                    padding: EdgeInsets.all(AppSpacingTokens.lg),
                    child: AppStateView.loading(),
                  ),
                ],
              },
              AppSectionHeading(l10n.filterDates),
              AppListItem(
                title: l10n.filterCreated,
                subtitle: filters.created.isAny
                    ? l10n.filterAnyTime
                    : formatDayRange(context, filters.created),
                leadingIcon: Icons.event,
                inset: false,
                onTap: pickRange,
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
