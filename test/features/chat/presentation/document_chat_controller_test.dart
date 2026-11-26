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
    return container;
  }

  ChatController chat(ProviderContainer c, int id) =>
      c.read(documentChatProvider(id).notifier);
  ChatConversation conversation(ProviderContainer c, int id) =>
      c.read(documentChatProvider(id));

  /// The Document Chat requests the app sent: path and body.
  List<Map<Object?, Object?>> documentChatRequests() => [
    for (final r in instance.requests)
      if (r.uri.path.startsWith('/api/chat/document/'))
        {'path': r.uri.path, ...r.data as Map<Object?, Object?>},
  ];

  setUp(
    () => instance = FakeInstance()
      ..documents = const [
        FakeDocument(4, title: 'Lease'),
        FakeDocument(9, title: 'Phone contract'),
      ],
  );

  test('asking sends the message to the Document\'s chat and builds the '
      'answer from the stream', () async {
    instance.documentChatChunks = [
      FakeSse.status(
        'The document is long – using the most relevant passages.',
      ),
      FakeSse.delta('The lease runs '),
      FakeSse.delta('until 2027.'),
      FakeSse.done(),
    ];
    final container = await connected();
    container.listen(documentChatProvider(4), (_, _) {});

    await chat(container, 4).ask('  How long does the lease run? ');

    expect(documentChatRequests(), [
      {
        'path': '/api/chat/document/4',
        'message': 'How long does the lease run?',
        'history': <Object?>[],
      },
    ]);
    final messages = conversation(container, 4).messages;
    expect(messages.map((m) => m.text), [
      'How long does the lease run?',
      'The lease runs until 2027.',
    ]);
    expect(messages.last.state, AnswerState.complete);
  });

  test('each Document keeps its own conversation and history', () async {
    final container = await connected();
    container.listen(documentChatProvider(4), (_, _) {});
    container.listen(documentChatProvider(9), (_, _) {});

    instance.documentChatChunks = [
      FakeSse.delta('Until 2027.'),
      FakeSse.done(),
    ];
    await chat(container, 4).ask('Until when?');
    instance.documentChatChunks = [FakeSse.delta('30 EUR.'), FakeSse.done()];
    await chat(container, 9).ask('What does it cost?');
    instance.documentChatChunks = [FakeSse.delta('3 months.'), FakeSse.done()];
    await chat(container, 4).ask('And the notice period?');

    expect(conversation(container, 9).messages.map((m) => m.text), [
      'What does it cost?',
      '30 EUR.',
    ]);
    expect(conversation(container, 4).messages.map((m) => m.text), [
      'Until when?',
      'Until 2027.',
      'And the notice period?',
      '3 months.',
    ]);
    expect(documentChatRequests().last, {
      'path': '/api/chat/document/4',
      'message': 'And the notice period?',
      'history': [
        {'role': 'user', 'content': 'Until when?'},
        {'role': 'assistant', 'content': 'Until 2027.'},
      ],
    });
  });

  test(
    'a conversation stays while its screen is closed and reopened',
    () async {
      final container = await connected();
      final listening = container.listen(documentChatProvider(4), (_, _) {});
      instance.documentChatChunks = [
        FakeSse.delta('Until 2027.'),
        FakeSse.done(),
      ];
      await chat(container, 4).ask('Until when?');

      listening.close();
      await container.pump();

      expect(conversation(container, 4).messages, hasLength(2));
    },
  );

  test(
    'a Document the Instance cannot find fails as not found, with retry',
    () async {
      final container = await connected();
      container.listen(documentChatProvider(77), (_, _) {});

      await chat(container, 77).ask('What is this?');

      final answer = conversation(container, 77).messages.last;
      expect(answer.state, AnswerState.failed);
      expect(answer.failure, isA<NotFoundError>());
      expect(conversation(container, 77).canRetry, isTrue);
    },
  );

  test('a new connection starts every Document Chat empty', () async {
    final container = await connected();
    container.listen(documentChatProvider(4), (_, _) {});
    await chat(container, 4).ask('Until when?');

    container.invalidate(instanceClientProvider);
    await container.pump();

    expect(conversation(container, 4).messages, isEmpty);
  });
}
