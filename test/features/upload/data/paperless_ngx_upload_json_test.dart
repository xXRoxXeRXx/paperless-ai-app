import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/upload/data/paperless_ngx/paperless_ngx_upload_json.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

void main() {
  group('parsePaperlessNgxTask', () {
    test('a v9 duplicate without a Document number is skipped', () {
      final update = parsePaperlessNgxTask({
        'status': 'FAILURE',
        'result': 'Letter.pdf: Not consuming Letter.pdf: It is a duplicate.',
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, isNull);
    });

    test('a v9 duplicate on 2.x names its Document as (#N)', () {
      final update = parsePaperlessNgxTask({
        'status': 'FAILURE',
        'result':
            'Bill.pdf: Not consuming Bill.pdf: It is a duplicate of '
            'Bill (#12)',
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, 12);
    });

    test('a v10 duplicate is read from result_data', () {
      final update = parsePaperlessNgxTask({
        'status': 'failure',
        'result_data': {'duplicate_of': 5, 'duplicate_in_trash': true},
        'related_document_ids': [5],
      });
      expect(update?.status, ProcessingStatus.skipped);
      expect(update?.documentId, 5);
    });

    test('another v10 failure is failed', () {
      for (final resultData in [
        null,
        <String, Object?>{},
        {'duplicate_of': null},
        {'error': 'OCR failed'},
      ]) {
        final update = parsePaperlessNgxTask({
          'status': 'failure',
          'result_data': resultData,
          'related_document_ids': <int>[],
        });
        expect(update?.status, ProcessingStatus.failed, reason: '$resultData');
        expect(update?.documentId, isNull);
      }
    });
  });
}
