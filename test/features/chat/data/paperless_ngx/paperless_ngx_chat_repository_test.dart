import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/chat_repository.dart';
import 'package:paperless_ai/features/chat/data/paperless_ngx/paperless_ngx_chat_repository.dart';

import '../../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;
  late PaperlessNgxClient client;
  late PaperlessNgxChatRepository repository;

  setUp(() {
    ngx = FakeNgxInstance()..uiSettings = {'ai_enabled': true};
    client = PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    );
    repository = PaperlessNgxChatRepository(client: client);
  });

  String withReference(int id) =>
      'Paid.\n\n__PAPERLESS_CHAT_METADATA__'
      '{"references":[{"id":$id,"title":"Bill"}]}';

  test('Archive Chat sends the question alone and gets Sources', () async {
    ngx.chatChunks = [withReference(8)];

    final events = await repository
        .archiveChat(
          question: 'How much?',
          history: const [ChatTurn(ChatRole.user, 'Earlier')],
        )
        .toList();

    expect(ngx.chatQuestions, [
      {'q': 'How much?'},
    ]);
    expect(events, [
      const ChatDelta('Paid.'),
      const ChatSources([
        ChatSource(number: 1, documentId: 8, title: 'Bill', citedInText: false),
      ]),
      const ChatDone(),
    ]);
  });

  test('Document Chat names the Document and leaves out its own '
      'reference', () async {
    const id = 4;
    ngx.documents = [FakeNgxDocument(id: id, title: 'Bill')];
    ngx.chatChunks = [withReference(id)];

    final events = await repository
        .documentChat(documentId: id, question: 'How much?')
        .toList();

    expect(ngx.chatQuestions, [
      {'q': 'How much?', 'document_id': id},
    ]);
    expect(events, [const ChatDelta('Paid.'), const ChatDone()]);
  });

  test('a missing Document is not found', () {
    expect(
      repository.documentChat(documentId: 9999, question: 'q').toList(),
      throwsA(isA<NotFoundError>()),
    );
  });

  test('AI switched off meanwhile is told apart, and makes the Capabilities '
      're-check', () async {
    ngx.uiSettings = {};
    final announced = <InstanceError>[];
    client.permissionErrors.listen(announced.add);
    await expectLater(
      repository.archiveChat(question: 'q').toList(),
      throwsA(
        isA<ConflictError>().having((e) => e.code, 'code', chatAiDisabledCode),
      ),
    );
    await pumpEventQueue();
    expect(announced, hasLength(1));
  });

  test('a question that is too long is a bad request', () {
    expect(
      repository.archiveChat(question: 'q' * 4001).toList(),
      throwsA(isA<BadRequestError>()),
    );
  });

  test(
    'the answer is done as soon as the Instance closes the stream',
    () async {
      ngx.chatStream = StreamController<String>();
      final received = <ChatEvent>[];
      repository.archiveChat(question: 'q').listen(received.add);
      ngx.chatStream!.add('A');
      await pumpEventQueue();
      expect(received, [const ChatDelta('A')]);

      await ngx.chatStream!.close();
      await pumpEventQueue();
      expect(received.last, const ChatDone());
      expect(ngx.chatCancellations, 0);
    },
  );

  test('cancelling closes the connection', () async {
    ngx.chatStream = StreamController<String>();
    final received = <ChatEvent>[];
    final subscription = repository
        .archiveChat(question: 'q')
        .listen(received.add);
    ngx.chatStream!.add('A');
    await pumpEventQueue();

    await subscription.cancel();
    await pumpEventQueue();

    expect(received, [const ChatDelta('A')]);
    expect(ngx.chatCancellations, 1);
  });

  test('has neither filters nor follow-ups', () async {
    expect(repository.hasFilters, isFalse);
    expect(repository.answersFollowUps, isFalse);
  });
}
