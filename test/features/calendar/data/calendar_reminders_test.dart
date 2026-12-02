import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/data/calendar_reminders.dart';

import '../../../support/fake_preference_store.dart';

CalendarEvent _event(int id, DateTime day, {String? time}) => CalendarEvent(
  id: id,
  documentId: 100 + id,
  title: 'Date $id',
  day: day,
  time: time,
  kind: CalendarEventKind.deadline,
);

void main() {
  group('planCalendarReminders', () {
    final now = DateTime(2026, 12, 2, 14, 30);

    test('reminds at 9 in the morning the lead days before each date', () {
      final plan = planCalendarReminders(
        [
          _event(1, DateTime(2026, 12, 10)),
          _event(2, DateTime(2026, 12, 20), time: '07:00'),
        ],
        leadDays: 3,
        now: now,
      );

      expect(
        [for (final r in plan) (r.event.id, r.at)],
        [(1, DateTime(2026, 12, 7, 9)), (2, DateTime(2026, 12, 17, 9))],
      );
    });

    test('leaves out reminders whose time has passed', () {
      final plan = planCalendarReminders(
        [
          _event(1, DateTime(2026, 12, 3)), // reminder today at 9: passed
          _event(2, DateTime(2026, 12, 4)), // reminder tomorrow at 9
          _event(3, DateTime(2026, 11, 20)), // a past date
        ],
        leadDays: 1,
        now: now,
      );

      expect([for (final r in plan) r.event.id], [2]);
    });

    test('keeps only the earliest reminders up to the limit', () {
      final plan = planCalendarReminders(
        [
          _event(3, DateTime(2027, 1, 30)),
          _event(1, DateTime(2027, 1, 10)),
          _event(2, DateTime(2027, 1, 20)),
        ],
        leadDays: 1,
        now: now,
        limit: 2,
      );

      expect([for (final r in plan) r.event.id], [1, 2]);
    });
  });

  group('reminder payload', () {
    test('names the Account and the Document', () {
      final payload = reminderPayload(accountId: 'acc-1', documentId: 42);

      expect(
        ReminderTarget.tryParse(payload),
        const ReminderTarget(accountId: 'acc-1', documentId: 42),
      );
    });

    test('anything else is no reminder', () {
      expect(ReminderTarget.tryParse(null), isNull);
      expect(ReminderTarget.tryParse('shortcut'), isNull);
      expect(ReminderTarget.tryParse('calendar-reminder:x:acc'), isNull);
    });
  });

  group('CalendarReminderSettings', () {
    test('are off, one day ahead, until the user picks', () async {
      final settings = await CalendarReminderSettings.read(
        FakePreferenceStore(),
      );

      expect(settings, CalendarReminderSettings.off);
      expect(settings.enabled, isFalse);
      expect(settings.leadDays, 1);
    });

    test('keep the choice for the next app start', () async {
      final store = FakePreferenceStore();
      await const CalendarReminderSettings(
        enabled: true,
        leadDays: 7,
      ).write(store);

      expect(
        await CalendarReminderSettings.read(store),
        const CalendarReminderSettings(enabled: true, leadDays: 7),
      );
    });

    test('an unknown lead time falls back to one day', () async {
      final store = FakePreferenceStore();
      await const CalendarReminderSettings(
        enabled: true,
        leadDays: 5,
      ).write(store);

      expect((await CalendarReminderSettings.read(store)).leadDays, 1);
    });
  });
}
