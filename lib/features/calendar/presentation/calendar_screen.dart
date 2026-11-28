import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button_group.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/calendar_event.dart';
import 'calendar_event_item.dart';
import 'calendar_providers.dart';

/// Which dates the Calendar lists.
enum CalendarRange { upcoming, past }

/// The Calendar: the appointments, due dates and deadlines the Instance
/// found in Documents, grouped by month. Upcoming dates run from today
/// on, earliest first; past dates run backwards from yesterday. Tapping
/// one opens its Document.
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
    final access = capabilities.value?.calendar;
    final unavailable = access == null
        ? null
        : switch (access) {
            Access.available => null,
            Access.missingPermission => l10n.accessCalendarMissingPermission,
            Access.disabledOnInstance => l10n.accessCalendarDisabled,
            Access.noWritableLibrary => null,
          };

    if (capabilities.isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.calendarTitle)),
        body: const AppStateView.loading(),
      );
    }

    if (unavailable != null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.calendarTitle)),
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
      appBar: AppBar(title: Text(l10n.calendarTitle)),
      body: switch (events) {
        AsyncValue(value: final all?) => AppRefresh(
          onRefresh: _refresh,
          child: _CalendarList(
            range: _range,
            onRangeChanged: (range) => setState(() => _range = range),
            events: _range == CalendarRange.upcoming
                ? all.where((e) => e.isUpcoming(today)).toList()
                : all
                      .where((e) => !e.isUpcoming(today))
                      .toList()
                      .reversed
                      .toList(),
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

/// The intro, the Upcoming/Past choice and the [events] of the chosen
/// range under month headings.
class _CalendarList extends StatelessWidget {
  const _CalendarList({
    required this.range,
    required this.onRangeChanged,
    required this.events,
  });

  final CalendarRange range;
  final ValueChanged<CalendarRange> onRangeChanged;
  final List<CalendarEvent> events;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final months = <(DateTime, List<CalendarEvent>)>[];
    for (final event in events) {
      final month = DateTime(event.day.year, event.day.month);
      if (months.isEmpty || months.last.$1 != month) {
        months.add((month, [event]));
      } else {
        months.last.$2.add(event);
      }
    }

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
        for (final (month, monthEvents) in months) ...[
          AppSectionHeading(DateFormat.yMMMM(locale).format(month)),
          AppSegmentedList(
            children: [
              for (final event in monthEvents)
                CalendarEventItem(key: ValueKey(event.id), event: event),
            ],
          ),
        ],
      ],
    );
  }
}
