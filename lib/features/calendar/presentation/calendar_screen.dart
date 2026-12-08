import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button_group.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../shell/presentation/app_shell.dart';
import '../data/calendar_schedule.dart';
import 'calendar_event_item.dart';
import 'calendar_providers.dart';

export '../data/calendar_schedule.dart' show CalendarRange;

/// The Calendar: the appointments, due dates and deadlines the Instance
/// found in Documents, grouped by month. Upcoming dates run from today
/// on, earliest first; past dates run backwards from yesterday. Tapping
/// one opens its Document; its button adds it to the device's calendar.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  CalendarRange _range = CalendarRange.upcoming;

  Future<void> _refresh() async {
    ref.invalidate(calendarEventsProvider);
    await ref
        .read(calendarEventsProvider.future)
        .then<void>((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final capabilities = ref.watch(capabilitiesProvider);
    final caps = capabilities.current;
    final access = caps?.calendar;
    final unavailable = access == null
        ? null
        : unavailableReasonText(
            l10n,
            access,
            missingPermission: l10n.accessCalendarMissingPermission,
            disabledOnInstance: l10n.accessCalendarDisabled,
          );

    final menuLeading = AppShellMenu.maybeOpen(context) == null
        ? null
        : const AppShellMenuButton();

    if (capabilities.detectionFailed) {
      return Scaffold(
        appBar: AppBar(leading: menuLeading),
        body: AppStateView.error(
          title: l10n.capabilitiesCheckFailed,
          message: errorText(l10n, capabilities.error),
          actionLabel: l10n.capabilitiesCheckAgain,
          onAction: () => ref.read(capabilitiesProvider.notifier).recheck(),
        ),
      );
    }

    if (caps == null) {
      return Scaffold(
        appBar: AppBar(leading: menuLeading),
        body: const AppStateView.loading(),
      );
    }

    if (unavailable != null) {
      return Scaffold(
        appBar: AppBar(leading: menuLeading),
        body: AppStateView(
          icon: Icons.calendar_month_outlined,
          title: l10n.calendarTitle,
          badge: l10n.chatUnavailableBadge,
          message: unavailable,
        ),
      );
    }

    final events = ref.watch(calendarEventsProvider);
    final today = ref.watch(nowProvider)();

    return Scaffold(
      appBar: AppBar(leading: menuLeading),
      body: switch (events) {
        AsyncValue(value: final all?) => AppRefresh(
          onRefresh: _refresh,
          child: _CalendarList(
            range: _range,
            onRangeChanged: (range) => setState(() => _range = range),
            months: calendarMonthGroups(all, range: _range, today: today),
          ),
        ),
        AsyncValue(:final error?) => AppStateView.error(
          title: l10n.calendarFailed,
          message: errorText(l10n, error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(calendarEventsProvider),
        ),
        _ => const AppStateView.loading(),
      },
    );
  }
}

/// The intro, the Upcoming/Past choice and the [months] of the chosen range
/// under month headings.
class _CalendarList extends StatelessWidget {
  const _CalendarList({
    required this.range,
    required this.onRangeChanged,
    required this.months,
  });

  final CalendarRange range;
  final ValueChanged<CalendarRange> onRangeChanged;
  final List<CalendarMonthGroup> months;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: listPagePadding.copyWith(bottom: AppSpacingTokens.lg),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacingTokens.md,
            vertical: AppSpacingTokens.sm,
          ),
          child: Text(
            l10n.calendarDescription,
            style: textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
          child: AppButtonGroup<CalendarRange>(
            options: [
              AppButtonGroupOption(
                value: CalendarRange.upcoming,
                label: l10n.calendarUpcoming,
              ),
              AppButtonGroupOption(
                value: CalendarRange.past,
                label: l10n.calendarPast,
              ),
            ],
            selected: range,
            onChanged: onRangeChanged,
          ),
        ),
        if (months.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacingTokens.xl),
            child: AppStateView(
              icon: Icons.event_available_outlined,
              title: range == CalendarRange.upcoming
                  ? l10n.calendarUpcomingEmptyTitle
                  : l10n.calendarPastEmptyTitle,
              message: range == CalendarRange.upcoming
                  ? l10n.calendarUpcomingEmptyBody
                  : null,
            ),
          ),
        for (final group in months) ...[
          AppSectionHeading(DateFormat.yMMMM(locale).format(group.month)),
          AppSegmentedList(
            children: [
              for (final event in group.events)
                CalendarEventItem(
                  key: ValueKey(event.id),
                  event: event,
                  canAddToCalendar: true,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
