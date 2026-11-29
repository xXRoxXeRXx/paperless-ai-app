import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/clock/iso_day.dart';

void main() {
  group('formatIsoDay', () {
    test('zero-pads year, month, and day', () {
      expect(formatIsoDay(DateTime(2026, 3, 4)), '2026-03-04');
      expect(formatIsoDay(DateTime(99, 12, 31)), '0099-12-31');
    });
  });

  group('tryParseIsoDay', () {
    test('parses YYYY-MM-DD as local midnight', () {
      expect(tryParseIsoDay('2026-05-09'), DateTime(2026, 5, 9));
    });

    test('returns null for timestamps, non-strings, and malformed input', () {
      expect(tryParseIsoDay('2026-05-09T12:30:00Z'), isNull);
      expect(tryParseIsoDay('2026-5-9'), isNull);
      expect(tryParseIsoDay(12345), isNull);
      expect(tryParseIsoDay(null), isNull);
    });
  });

  group('tryParseIsoDateOrDay', () {
    test('parses YYYY-MM-DD as local midnight', () {
      expect(tryParseIsoDateOrDay('2026-05-09'), DateTime(2026, 5, 9));
    });

    test('parses full ISO-8601 timestamps into local time', () {
      final parsed = tryParseIsoDateOrDay('2026-05-09T12:30:00Z');
      expect(parsed, DateTime.utc(2026, 5, 9, 12, 30).toLocal());
    });

    test('returns null for invalid values', () {
      expect(tryParseIsoDateOrDay('not-a-date'), isNull);
      expect(tryParseIsoDateOrDay(null), isNull);
    });
  });
}
