import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/trash/data/paperless_ai/paperless_ai_trash_json.dart';

void main() {
  final deletedAtMs = DateTime.utc(2026, 11, 20, 14, 30).millisecondsSinceEpoch;
  final purgeAtMs = DateTime.utc(2026, 12, 20, 14, 30).millisecondsSinceEpoch;

  group('parsePaperlessAiTrashedDocument', () {
    test('parses Document fields and deletion metadata', () {
      final parsed = parsePaperlessAiTrashedDocument({
        'id': 10,
        'title': 'Old Invoice',
        'created': '2026-10-03',
        'correspondent': 3,
        'library_id': 1,
        'deletedAt': deletedAtMs,
        'deletedBy': 'anna',
        'purgeAt': purgeAtMs,
      });

      expect(parsed, isNotNull);
      expect(parsed!.id, 10);
      expect(parsed.title, 'Old Invoice');
      expect(parsed.libraryId, 1);
      expect(parsed.correspondentId, 3);
      expect(parsed.deletedAt?.toUtc(), DateTime.utc(2026, 11, 20, 14, 30));
      expect(parsed.deletedBy, 'anna');
      expect(parsed.purgeAt?.toUtc(), DateTime.utc(2026, 12, 20, 14, 30));
    });

    test('returns null when id is missing', () {
      expect(parsePaperlessAiTrashedDocument({'title': 'No id'}), isNull);
    });
  });
}
