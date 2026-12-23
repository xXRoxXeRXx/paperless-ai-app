import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/paperless_ai_chat_repository.dart';

import '../../../support/fake_instance.dart';

/// Refuses every request with 409 `not_configured`.
class _NotConfigured implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"error":"No AI provider is configured","code":"not_configured"}',
    409,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  late FakeInstance instance;
  late PaperlessAiChatRepository repository;

  setUp(() {
    instance = FakeInstance()..documents = const [FakeDocument(1)];
    repository = PaperlessAiChatRepository(
      client: InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: instance,
      ),
    );
  });

  test('Archive Chat without an AI provider is not configured', () async {
    instance.aiConfigured = false;

    await expectLater(
      repository.archiveChat(question: 'How much?').toList(),
      throwsA(isA<ChatNotConfiguredError>()),
    );
  });

  test('Document Chat refused for want of an AI provider is not configured, '
      'too', () async {
    final refused = PaperlessAiChatRepository(
      client: InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: _NotConfigured(),
      ),
    );

    await expectLater(
      refused.documentChat(documentId: 1, question: 'How much?').toList(),
      throwsA(isA<ChatNotConfiguredError>()),
    );
  });

  test('Archive Chat switched off stays a conflict', () async {
    instance.ragEnabled = false;

    await expectLater(
      repository.archiveChat(question: 'How much?').toList(),
      throwsA(isA<ConflictError>()),
    );
  });

  test('Document Chat about a missing Document says so', () async {
    expect(
      await repository
          .documentChat(documentId: 9, question: 'How much?')
          .toList(),
      [
        const ChatStreamError(
          'Request failed (404): Not found',
          reason: ChatErrorReason.documentUnavailable,
        ),
      ],
    );
  });

  test('Document Chat keeps other errors as received', () async {
    for (final message in [
      'Model rate limited (429)',
      'Document 40412 timed out',
    ]) {
      instance.documentChatChunks = [FakeSse.error(message)];

      expect(
        await repository
            .documentChat(documentId: 1, question: 'How much?')
            .toList(),
        [ChatStreamError(message)],
      );
    }
  });
}
