import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';

import '../../../support/fake_chat_history_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_install_marker.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_pending_upload_store.dart';

void main() {
  late FakeInstance instance;

  Future<ProviderContainer> connected() async {
    final container = ProviderContainer(
      overrides: [
        instanceHttpAdapterProvider.overrideWithValue(instance),
        credentialStoreProvider.overrideWithValue(
          FakeCredentialStore(
            Credentials(
              url: InstanceUrl.parse(FakeInstance.baseUrl),
              apiKey: FakeInstance.validKey,
            ),
          ),
        ),
        appCacheProvider.overrideWithValue(FakeAppCache()),
        installMarkerProvider.overrideWithValue(FakeInstallMarker()),
        chatHistoryStoreProvider.overrideWithValue(FakeChatHistoryStore()),
        pendingUploadStoreProvider.overrideWithValue(FakePendingUploadStore()),
      ],
    );
    addTearDown(container.dispose);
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

  test(
    'asking sends the question and builds the answer from the stream',
    () async {
      instance.chatChunks = [
        FakeSse.status('Searching documents…'),
        FakeSse.sources(const [
          FakeSemanticSource(8, title: 'Water bill', score: 0.8),
        ]),
        FakeSse.delta('You paid '),
        FakeSse.delta('40 EUR [1].'),
        FakeSse.done(),
      ];
      final container = await connected();

      await chat(container).ask('  What did I pay for water?  ');
      await pumpEventQueue();

      expect(chatRequests().single, {
        'question': 'What did I pay for water?',
        'history': <Object?>[],
      });
      final messages = conversation(container).messages;
      expect(messages, hasLength(2));
      expect(messages[0].role, ChatRole.user);
      expect(messages[0].text, 'What did I pay for water?');
      final answer = messages[1];
      expect(answer.role, ChatRole.assistant);
      expect(answer.text, 'You paid 40 EUR [1].');
      expect(answer.state, AnswerState.complete);
      expect(answer.progress, isNull);
      expect(answer.sources.single.title, 'Water bill');
      expect(conversation(container).isAnswering, isFalse);
    },
  );

  test('status lines show until the answer text starts', () async {
    final stream = StreamController<String>();
    instance.chatStream = stream;
    final container = await connected();

    unawaited(chat(container).ask('q'));
    stream.add(FakeSse.status('Searching documents…'));
    await pumpEventQueue();
    expect(
      conversation(container).messages.last.progress,
      'Searching documents…',
    );
    expect(conversation(container).isAnswering, isTrue);

    stream.add(FakeSse.delta('Hi'));
    await pumpEventQueue();
    expect(conversation(container).messages.last.progress, isNull);
    expect(conversation(container).messages.last.text, 'Hi');
    await stream.close();
  });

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

  test('stopping cancels the stream and keeps the text so far', () async {
    final stream = StreamController<String>();
    instance.chatStream = stream;
    final container = await connected();
    unawaited(chat(container).ask('q'));
    stream.add(FakeSse.delta('Partial'));
    await pumpEventQueue();

    await chat(container).stop();
    await pumpEventQueue();

    final answer = conversation(container).messages.last;
    expect(answer.state, AnswerState.stopped);
    expect(answer.text, 'Partial');
    expect(conversation(container).isAnswering, isFalse);
    expect(instance.chatCancellations, 1);
  });

  test('a stream that ends without done is reported as cut off', () async {
    instance.chatChunks = [FakeSse.delta('Half')];
    final container = await connected();

    await chat(container).ask('q');
    await pumpEventQueue();

    final answer = conversation(container).messages.last;
    expect(answer.state, AnswerState.failed);
    expect(answer.failure, isA<ChatInterrupted>());
    expect(answer.text, 'Half');
  });

  test('an error event fails the answer with the Instance message', () async {
    instance.chatChunks = [FakeSse.error('Invalid API key')];
    final container = await connected();

    await chat(container).ask('q');
    await pumpEventQueue();

    final answer = conversation(container).messages.last;
    expect(answer.state, AnswerState.failed);
    expect(answer.failure, const ChatStreamError('Invalid API key'));
  });

  test('a refused request fails the answer with its error', () async {
    instance.ragEnabled = false;
    final container = await connected();

    await chat(container).ask('q');
    await pumpEventQueue();

    final answer = conversation(container).messages.last;
    expect(answer.state, AnswerState.failed);
    expect(answer.failure, isA<ConflictError>());
  });

  test('retry asks the failed question again with the same history', () async {
    final container = await connected();
    await chat(container).ask('first');
    await pumpEventQueue();
    instance.networkFailure = FakeNetworkFailure.unreachable;
    await chat(container).ask('second');
    await pumpEventQueue();
    expect(
      conversation(container).messages.last.failure,
      isA<UnreachableError>(),
    );

    instance.networkFailure = null;
    await chat(container).retry();
    await pumpEventQueue();

    final messages = conversation(container).messages;
    expect(messages.map((m) => m.text), [
      'first',
      'No Document mentions that.',
      'second',
      'No Document mentions that.',
    ]);
    expect(messages.last.state, AnswerState.complete);
    expect(chatRequests().last['question'], 'second');
    expect(chatRequests().last['history'], [
      {'role': 'user', 'content': 'first'},
      {'role': 'assistant', 'content': 'No Document mentions that.'},
    ]);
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
