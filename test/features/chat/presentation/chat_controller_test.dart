import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

void main() {
  late FakeInstance instance;

  Future<ProviderContainer> connected() async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );
    await container.read(connectionControllerProvider.future);
    container.listen(archiveChatProvider, (_, _) {});
    return container;
  }

  ChatController chat(ProviderContainer c) =>
      c.read(archiveChatProvider.notifier);
  ChatConversation conversation(ProviderContainer c) =>
      c.read(archiveChatProvider);

  /// The `/api/rag/chat` requests the app sent.
  List<Map<Object?, Object?>> chatRequests() => [
    for (final r in instance.requests)
      if (r.uri.path == '/api/rag/chat') r.data as Map<Object?, Object?>,
  ];

  setUp(() => instance = FakeInstance());

  test('sources may arrive among the deltas', () async {
    instance.chatChunks = [
      FakeSse.delta('A [1]'),
      FakeSse.sources(const [FakeSemanticSource(3, title: 'T', score: 1)]),
      FakeSse.delta(' B'),
      FakeSse.done(),
    ];
    final container = await connected();

    await chat(container).ask('q');
    await pumpEventQueue();

    final answer = conversation(container).messages.last;
    expect(answer.text, 'A [1] B');
    expect(answer.sources.single.documentId, 3);
  });

  test('earlier turns go along as history, at most the last 50', () async {
    final container = await connected();
    for (var i = 1; i <= 27; i++) {
      await chat(container).ask('question $i');
      await pumpEventQueue();
    }

    // 26 earlier questions with answers are 52 turns: the first two drop.
    final history = chatRequests().last['history']! as List;
    expect(history, hasLength(50));
    expect(history.first, {'role': 'user', 'content': 'question 2'});
    expect(history.last, {
      'role': 'assistant',
      'content': 'No Document mentions that.',
    });
    expect(chatRequests().last['question'], 'question 27');
  });

  test('a blank question is not sent', () async {
    final container = await connected();

    await chat(container).ask('   ');

    expect(chatRequests(), isEmpty);
    expect(conversation(container).messages, isEmpty);
  });

  test('no new question is sent while an answer is streaming', () async {
    final stream = StreamController<String>();
    instance.chatStream = stream;
    final container = await connected();
    unawaited(chat(container).ask('one'));
    await pumpEventQueue();

    await chat(container).ask('two');

    expect(chatRequests(), hasLength(1));
    await stream.close();
  });
}
