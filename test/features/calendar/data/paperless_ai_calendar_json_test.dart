import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/calendar/data/calendar_event.dart';
import 'package:paperless_ai/features/calendar/data/paperless_ai_calendar_json.dart';

void main() {
  group('parsePaperlessAiCalendarEvent', () {
    test('reads an entry of GET /api/calendar', () {
      final event = parsePaperlessAiCalendarEvent({
        'id': 3,
        'documentId': 7,
        'documentTitle': 'Garage letter',
        'url': 'https://paperless.example/documents/7',
        'title': 'Car inspection',
        'date': '2026-11-27',
        'time': '09:30',
        'kind': 'appointment',
        'dismissed': false,
      })!;
      expect(event.day, DateTime(2026, 11, 27));
      expect(event.time, '09:30');
      expect(event.kind, CalendarEventKind.appointment);
      expect(event.documentTitle, 'Garage letter');
    });

    test('an unknown kind becomes other; a malformed date drops the '
        'entry', () {
      final base = {
        'id': 1,
        'documentId': 2,
        'title': 'Something',
        'date': '2026-01-05',
        'time': null,
        'kind': 'birthday',
      };
      expect(
        parsePaperlessAiCalendarEvent(base)!.kind,
        CalendarEventKind.other,
      );
      expect(
        parsePaperlessAiCalendarEvent({...base, 'date': '05.01.2026'}),
        isNull,
      );
      expect(parsePaperlessAiCalendarEvent('nope'), isNull);
    });
  });
}
