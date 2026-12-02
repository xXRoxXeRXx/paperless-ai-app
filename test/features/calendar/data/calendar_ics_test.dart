import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/data/calendar_ics.dart';

void main() {
  final stamp = DateTime.utc(2026, 12, 2, 8, 30, 5);

  test('an all-day date becomes a one-day event', () {
    final ics = calendarEventIcs(
      CalendarEvent(
        id: 7,
        documentId: 42,
        title: 'Pay invoice',
        day: DateTime(2026, 12, 31),
        kind: CalendarEventKind.due,
      ),
      description: 'From the Document: Invoice',
      stamp: stamp,
    );

    expect(
      ics,
      'BEGIN:VCALENDAR\r\n'
      'VERSION:2.0\r\n'
      'PRODID:-//Paperless-AI Mobile//Calendar//EN\r\n'
      'BEGIN:VEVENT\r\n'
      'UID:calendar-7-document-42@paperless-ai-app\r\n'
      'DTSTAMP:20261202T083005Z\r\n'
      'DTSTART;VALUE=DATE:20261231\r\n'
      'DTEND;VALUE=DATE:20270101\r\n'
      'SUMMARY:Pay invoice\r\n'
      'DESCRIPTION:From the Document: Invoice\r\n'
      'END:VEVENT\r\n'
      'END:VCALENDAR\r\n',
    );
  });

  test('a timed date starts at its local time and lasts an hour', () {
    final ics = calendarEventIcs(
      CalendarEvent(
        id: 1,
        documentId: 2,
        title: 'Dentist',
        day: DateTime(2026, 3, 9),
        time: '14:05',
        kind: CalendarEventKind.appointment,
      ),
      description: 'x',
      stamp: stamp,
    );

    expect(ics, contains('DTSTART:20260309T140500\r\n'));
    expect(ics, contains('DTEND:20260309T150500\r\n'));
  });

  test('a time it cannot read leaves the date all-day', () {
    final ics = calendarEventIcs(
      CalendarEvent(
        id: 1,
        documentId: 2,
        title: 'Dentist',
        day: DateTime(2026, 3, 9),
        time: 'noon',
        kind: CalendarEventKind.appointment,
      ),
      description: 'x',
      stamp: stamp,
    );

    expect(ics, contains('DTSTART;VALUE=DATE:20260309\r\n'));
  });

  test('text escapes the characters iCalendar reserves', () {
    final ics = calendarEventIcs(
      CalendarEvent(
        id: 1,
        documentId: 2,
        title: r'Rent; Garage, Back\Yard',
        day: DateTime(2026, 3, 9),
        kind: CalendarEventKind.due,
      ),
      description: 'Line one\nLine two',
      stamp: stamp,
    );

    expect(
      ics,
      contains(
        r'SUMMARY:Rent\; Garage\, Back\\Yard'
        '\r\n',
      ),
    );
    expect(
      ics,
      contains(
        r'DESCRIPTION:Line one\nLine two'
        '\r\n',
      ),
    );
  });

  test('long lines fold at 75 octets without splitting a character', () {
    final title = 'Ä' * 60;
    final ics = calendarEventIcs(
      CalendarEvent(
        id: 1,
        documentId: 2,
        title: title,
        day: DateTime(2026, 3, 9),
        kind: CalendarEventKind.due,
      ),
      description: 'x',
      stamp: stamp,
    );

    final lines = ics.split('\r\n');
    final start = lines.indexWhere((l) => l.startsWith('SUMMARY:'));
    final folded = [lines[start]];
    for (var i = start + 1; lines[i].startsWith(' '); i++) {
      folded.add(lines[i]);
    }
    expect(folded.length, greaterThan(1));
    for (final line in folded) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
    final unfolded =
        folded.first + folded.skip(1).map((String l) => l.substring(1)).join();
    expect(unfolded, 'SUMMARY:$title');
  });
}
