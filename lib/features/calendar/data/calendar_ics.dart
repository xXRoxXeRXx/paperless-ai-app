import 'dart:convert';

import 'calendar_event.dart';

/// How long a timed date lasts in the device's calendar; the Instance
/// only knows when it starts.
const _timedEventLength = Duration(hours: 1);

/// [event] as an iCalendar file (RFC 5545) with one event, for the
/// device's calendar app: an all-day event, or one hour from its time.
/// The time is floating (the device's own time zone), as the Instance
/// gives it. [description] names the Document it comes from; [stamp] is
/// when the file was made.
String calendarEventIcs(
  CalendarEvent event, {
  required String description,
  required DateTime stamp,
}) {
  final start = _startOf(event);
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Paperless-AI Mobile//Calendar//EN',
    'BEGIN:VEVENT',
    'UID:calendar-${event.id}-document-${event.documentId}@paperless-ai-app',
    'DTSTAMP:${_dateTime(stamp.toUtc())}Z',
    if (start == null) ...[
      'DTSTART;VALUE=DATE:${_date(event.day)}',
      'DTEND;VALUE=DATE:${_date(_nextDay(event.day))}',
    ] else ...[
      'DTSTART:${_dateTime(start)}',
      'DTEND:${_dateTime(start.add(_timedEventLength))}',
    ],
    'SUMMARY:${_text(event.title)}',
    'DESCRIPTION:${_text(description)}',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return lines.map((line) => '${_fold(line)}\r\n').join();
}

/// Start, exclusive end and all-day flag for handing [event] to a calendar
/// app: UTC midnight to next UTC midnight for an all-day date, or one hour
/// from its local time.
({DateTime start, DateTime end, bool allDay}) calendarEventSpan(
  CalendarEvent event,
) {
  final start = _startOf(event);
  if (start == null) {
    final day = event.day;
    return (
      start: DateTime.utc(day.year, day.month, day.day),
      end: DateTime.utc(day.year, day.month, day.day + 1),
      allDay: true,
    );
  }
  return (start: start, end: start.add(_timedEventLength), allDay: false);
}

/// When a timed [event] starts; null for an all-day one, and for a time
/// that is not `HH:MM`.
DateTime? _startOf(CalendarEvent event) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(event.time ?? '');
  if (match == null) return null;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  if (hour > 23 || minute > 59) return null;
  final day = event.day;
  return DateTime(day.year, day.month, day.day, hour, minute);
}

DateTime _nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

String _two(int n) => n.toString().padLeft(2, '0');

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}'
    '${_two(d.month)}${_two(d.day)}';

String _dateTime(DateTime d) =>
    '${_date(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';

/// Escapes what a TEXT value may not hold as is.
String _text(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll(RegExp(r'\r\n|\r|\n'), r'\n');

/// Folds [line] into lines of at most 75 octets, each continuation
/// starting with a space, never inside a character.
String _fold(String line) {
  const limit = 75;
  final out = StringBuffer();
  var octets = 0;
  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (octets + size > limit) {
      out.write('\r\n ');
      octets = 1;
    }
    out.write(char);
    octets += size;
  }
  return out.toString();
}
