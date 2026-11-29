import 'package:flutter/foundation.dart';

import 'calendar_event.dart';

/// Which dates the Calendar lists.
enum CalendarRange { upcoming, past }

/// Consecutive [CalendarEvent]s belonging to the same calendar [month]
/// (represented as the first day of that month at local midnight).
@immutable
class CalendarMonthGroup {
  const CalendarMonthGroup({required this.month, required this.events});

  final DateTime month;
  final List<CalendarEvent> events;
}

/// Filters sorted [events] (earliest first) to the requested [range] relative
/// to [today]. Upcoming dates run earliest first from [today] on; past dates
/// run most recent first backwards from yesterday.
List<CalendarEvent> filterCalendarEvents(
  List<CalendarEvent> events, {
  required CalendarRange range,
  required DateTime today,
}) => switch (range) {
  CalendarRange.upcoming => [
    for (final event in events)
      if (event.isUpcoming(today)) event,
  ],
  CalendarRange.past => [
    for (final event in events.reversed)
      if (!event.isUpcoming(today)) event,
  ],
};

/// Groups already-ordered [events] into consecutive [CalendarMonthGroup]s.
List<CalendarMonthGroup> groupCalendarEventsByMonth(
  List<CalendarEvent> events,
) {
  final groups = <CalendarMonthGroup>[];
  for (final event in events) {
    final month = DateTime(event.day.year, event.day.month);
    if (groups.isEmpty || groups.last.month != month) {
      groups.add(CalendarMonthGroup(month: month, events: [event]));
    } else {
      groups.last.events.add(event);
    }
  }
  return groups;
}

/// Filters [events] for [range] relative to [today] and groups them by month.
List<CalendarMonthGroup> calendarMonthGroups(
  List<CalendarEvent> events, {
  required CalendarRange range,
  required DateTime today,
}) => groupCalendarEventsByMonth(
  filterCalendarEvents(events, range: range, today: today),
);
