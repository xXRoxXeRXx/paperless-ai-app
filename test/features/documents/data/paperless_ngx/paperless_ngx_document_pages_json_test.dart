import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_pages_repository.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_document_pages_json.dart';

void main() {
  group('parsePaperlessNgxPageEditTask', () {
    test('reads v9 and v10 statuses and the failure text', () {
      expect(
        parsePaperlessNgxPageEditTask({'status': 'PENDING'}),
        isA<PageEditRunning>(),
      );
      expect(
        parsePaperlessNgxPageEditTask({'status': 'success'}),
        isA<PageEditDone>(),
      );
      expect(
        parsePaperlessNgxPageEditTask({
          'status': 'FAILURE',
          'result': 'Error performing PDF edit',
        }),
        isA<PageEditFailed>().having(
          (f) => f.message,
          'message',
          'Error performing PDF edit',
        ),
      );
      expect(
        parsePaperlessNgxPageEditTask({
          'status': 'failure',
          'result_message': 'Broken',
        }),
        isA<PageEditFailed>().having((f) => f.message, 'message', 'Broken'),
      );
      expect(parsePaperlessNgxPageEditTask(null), isA<PageEditRunning>());
    });
  });
}
