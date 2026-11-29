import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/presentation/chat_text.dart';

void main() {
  group('classifyDocumentChatFailure', () {
    test('maps a 404 stream error message to NotFoundError', () {
      expect(
        classifyDocumentChatFailure(
          const ChatStreamError('Request failed (404)'),
        ),
        isA<NotFoundError>(),
      );
    });

    test('preserves non-404 stream errors unchanged', () {
      const error = ChatStreamError('Model rate limited (429)');
      expect(classifyDocumentChatFailure(error), same(error));
    });

    test('does not match 404 as part of a larger number', () {
      const error = ChatStreamError('Document 40412 timed out');
      expect(classifyDocumentChatFailure(error), same(error));
    });
  });
}
