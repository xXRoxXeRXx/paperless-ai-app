import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_entry_id.dart';

void main() {
  test('every id reads back as it was written', () {
    for (final text in [
      for (final kind in ArchiveEntryKind.values)
        kind.hasId ? '${kind.code}/42' : kind.code,
      'tag/7/2',
      'correspondent/7/2',
      'type/7/2',
    ]) {
      expect('${ArchiveEntryId.tryParse(text)}', text);
    }
  });

  test('refuses what other apps may send instead of an id', () {
    for (final text in [
      '',
      '/',
      'nope',
      'root/1',
      'doc',
      'doc/',
      'doc/x',
      'doc/-1',
      'doc/1/2',
      'doc/1/2/3',
      'doc/../1',
      'tag/7/x',
      'doc/1234567890123456',
      'up/0123456789abcdef01234567',
    ]) {
      expect(ArchiveEntryId.tryParse(text), isNull, reason: text);
    }
  });
}
