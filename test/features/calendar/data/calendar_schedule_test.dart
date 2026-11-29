import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/data/calendar_schedule.dart';

CalendarEvent _event(int id, DateTime day, {String? time}) => CalendarEvent(
  id: id,
  documentId: id,
  title: 'Event $id',
  day: day,
  time: time,
  kind: CalendarEventKind.appointment,
);

void main() {
  final today = DateTime(2026, 6, 15, 14, 30);
  final events = [
    _event(1, DateTime(2026, 4, 10)),
    _event(2, DateTime(2026, 5, 2)),
    _event(3, DateTime(2026, 5, 20)),
    _event(4, DateTime(2026, 6, 14)),
    _event(5, DateTime(2026, 6, 15)),
    _event(6, DateTime(2026, 6, 22)),
    _event(7, DateTime(2026, 7, 3)),
  ];

  group('filterCalendarEvents', () {
    test('upcoming includes today and later in ascending order', () {
      final result = filterCalendarEvents(
        events,
        range: CalendarRange.upcoming,
        today: today,
      );
      expect(result.map((e) => e.id), [5, 6, 7]);
    });

    test('past includes dates before today in reverse order', () {
      final result = filterCalendarEvents(
        events,
        range: CalendarRange.past,
        today: today,
      );
      expect(result.map((e) => e.id), [4, 3, 2, 1]);
    });
  });

  group('calendarMonthGroups', () {
    test('groups upcoming events by ascending month', () {
      final groups = calendarMonthGroups(
        events,
        range: CalendarRange.upcoming,
        today: today,
      );
      expect(groups.map((g) => g.month), [
        DateTime(2026, 6),
        DateTime(2026, 7),
      ]);
      expect(groups[0].events.map((e) => e.id), [5, 6]);
      expect(groups[1].events.map((e) => e.id), [7]);
    });

    test('groups past events by descending month', () {
      final groups = calendarMonthGroups(
        events,
        range: CalendarRange.past,
        today: today,
      );
      expect(groups.map((g) => g.month), [
        DateTime(2026, 6),
        DateTime(2026, 5),
        DateTime(2026, 4),
      ]);
      expect(groups[0].events.map((e) => e.id), [4]);
      expect(groups[1].events.map((e) => e.id), [3, 2]);
      expect(groups[2].events.map((e) => e.id), [1]);
    });

    test('returns empty list when no events match', () {
      expect(
        calendarMonthGroups(
          const [],
          range: CalendarRange.upcoming,
          today: today,
        ),
        isEmpty,
      );
    });
  });
}
