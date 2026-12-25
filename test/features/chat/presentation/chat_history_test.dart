import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';
import 'package:paperless_ai/features/chat/presentation/chat_history_controller.dart';

import '../../../support/fake_account_stores.dart';
import '../../../support/fake_app_log_store.dart';
import '../../../support/fake_app_lock.dart';
import '../../../support/fake_chat_history_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';
import '../../../support/sign_in.dart';

void main() {
  late FakeInstance instance;
  late FakeChatHistoryStore history;

  /// A connected app start on the same device: every call shares the
  /// [history] store, so a second call stands for a restart.
  Future<ProviderContainer> start({
    FakeClock? clock,
    FakeAppLogStore? logs,
  }) async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
      history: history,
      clock: clock,
      logs: logs,
    );
    await container.read(connectionControllerProvider.future);
    container.listen(archiveChatProvider, (_, _) {});
    return container;
  }

  Future<List<SavedChat>> pastChats(ProviderContainer c) =>
      c.read(chatHistoryProvider.future);

  List<String> texts(ChatConversation conversation) =>
      conversation.messages.map((m) => m.text).toList();

  /// The `/api/rag/chat` requests the app sent.
  List<Map<Object?, Object?>> chatRequests() => [
    for (final r in instance.requests)
      if (r.uri.path == '/api/rag/chat') r.data as Map<Object?, Object?>,
  ];

  void answerWith(String text) =>
      instance.chatChunks = [FakeSse.delta(text), FakeSse.done()];

  setUp(() {
    instance = FakeInstance();
    history = FakeChatHistoryStore();
  });

  test('an answered Archive Chat is kept on the device and listed after a '
      'restart, with its Sources', () async {
    instance.chatChunks = [
      FakeSse.sources(const [
        FakeSemanticSource(8, title: 'Water bill', score: 0.8),
      ]),
      FakeSse.delta('You paid 40 EUR [1].'),
      FakeSse.done(),
    ];
    final first = await start();
    await first.read(archiveChatProvider.notifier).ask('Water costs?');
    first.dispose();

    final restarted = await start();
    final chats = await pastChats(restarted);

    expect(chats, hasLength(1));
    expect(chats.single.title, 'Water costs?');
    expect(chats.single.key, isA<ArchiveChatKey>());
    expect(chats.single.messages.map((m) => m.text), [
      'Water costs?',
      'You paid 40 EUR [1].',
    ]);
    expect(chats.single.messages.last.sources.single.documentId, 8);
    expect(chats.single.messages.last.state, AnswerState.complete);
  });

  test('a past Archive Chat can be continued: the earlier turns are sent '
      'and the same entry is updated', () async {
    answerWith('40 EUR.');
    final first = await start();
    await first.read(archiveChatProvider.notifier).ask('Water costs?');
    first.dispose();

    final restarted = await start();
    final key = (await pastChats(restarted)).single.key as ArchiveChatKey;
    final chat = restarted.read(archiveChatProvider.notifier);
    await chat.open(key);
    expect(texts(restarted.read(archiveChatProvider)), [
      'Water costs?',
      '40 EUR.',
    ]);
    answerWith('35 EUR.');
    await chat.ask('And the year before?');

    expect(chatRequests().last['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    final chats = await pastChats(restarted);
    expect(chats, hasLength(1));
    expect(chats.single.messages.map((m) => m.text), [
      'Water costs?',
      '40 EUR.',
      'And the year before?',
      '35 EUR.',
    ]);
  });

  test('a new Archive Chat starts empty and is kept as a second entry, '
      'most recent first', () async {
    final container = await start();
    final chat = container.read(archiveChatProvider.notifier);
    answerWith('40 EUR.');
    await chat.ask('Water costs?');

    await chat.startNew();
    expect(container.read(archiveChatProvider).messages, isEmpty);
    answerWith('Until 2027.');
    await chat.ask('When does the lease end?');

    expect(chatRequests().last['history'], isEmpty);
    expect((await pastChats(container)).map((c) => c.title), [
      'When does the lease end?',
      'Water costs?',
    ]);
  });

  test('a Document Chat is kept per Document and continues after a '
      'restart', () async {
    instance.documents = const [FakeDocument(4, title: 'Lease')];
    instance.documentChatChunks = [
      FakeSse.delta('Until 2027.'),
      FakeSse.done(),
    ];
    final first = await start();
    first.listen(documentChatProvider(4), (_, _) {});
    await first.read(documentChatProvider(4).notifier).ask('Until when?');
    first.dispose();

    final restarted = await start();
    restarted.listen(documentChatProvider(4), (_, _) {});
    restarted.listen(documentChatProvider(9), (_, _) {});
    await restarted.read(documentChatProvider(4).notifier).restored;
    await restarted.read(documentChatProvider(9).notifier).restored;

    expect(texts(restarted.read(documentChatProvider(4))), [
      'Until when?',
      'Until 2027.',
    ]);
    expect(restarted.read(documentChatProvider(9)).messages, isEmpty);
    final chats = await pastChats(restarted);
    expect(chats.single.key, const DocumentChatKey(4));
  });

  test('retrying while a past chat is being opened acts on the opened '
      'chat', () async {
    final container = await start();
    final chat = container.read(archiveChatProvider.notifier);
    answerWith('40 EUR.');
    await chat.ask('Water costs?');
    final key = (await pastChats(container)).single.key as ArchiveChatKey;
    await chat.startNew();
    instance.serverErrorStatus = 500;
    await chat.ask('When does the lease end?');
    instance.serverErrorStatus = null;
    final sent = chatRequests().length;

    final opening = chat.open(key);
    await chat.regenerate();
    await opening;

    expect(chatRequests(), hasLength(sent));
    expect(texts(container.read(archiveChatProvider)), [
      'Water costs?',
      '40 EUR.',
    ]);
  });

  test('chats that end at the same time are all kept', () async {
    final container = await start();
    final history = container.read(chatHistoryProvider.notifier);
    SavedChat chat(ChatKey key, String question) => SavedChat(
      key: key,
      updatedAt: DateTime(2026, 11, 26),
      messages: [
        ChatMessage.question(question),
        const ChatMessage.answer(text: 'Yes.', state: AnswerState.complete),
      ],
    );

    await Future.wait([
      history.save(
        chat(ArchiveChatKey.next(DateTime(2026, 11, 26)), 'Water costs?'),
      ),
      history.save(chat(const DocumentChatKey(4), 'Until when?')),
    ]);

    expect(
      (await pastChats(container)).map((c) => c.title),
      unorderedEquals(['Water costs?', 'Until when?']),
    );
  });

  test('a failed answer and its question are not kept', () async {
    instance.serverErrorStatus = 500;
    final container = await start();
    await container.read(archiveChatProvider.notifier).ask('Water costs?');

    expect(await pastChats(container), isEmpty);
    expect(history.records, isEmpty);
  });

  test('deleting a chat removes it from the device and empties it when it '
      'is open', () async {
    final container = await start();
    final chat = container.read(archiveChatProvider.notifier);
    answerWith('40 EUR.');
    await chat.ask('Water costs?');
    await chat.startNew();
    answerWith('Until 2027.');
    await chat.ask('When does the lease end?');
    final open = (await pastChats(container)).first;

    await container.read(chatHistoryProvider.notifier).delete(open.key);
    await pumpEventQueue();

    expect((await pastChats(container)).map((c) => c.title), ['Water costs?']);
    expect(history.records.keys, isNot(contains(open.key.id)));
    expect(container.read(archiveChatProvider).messages, isEmpty);
  });

  test(
    'deleting all chats removes every conversation from the device',
    () async {
      instance.documents = const [FakeDocument(4, title: 'Lease')];
      final container = await start();
      container.listen(documentChatProvider(4), (_, _) {});
      answerWith('40 EUR.');
      await container.read(archiveChatProvider.notifier).ask('Water costs?');
      await container.read(documentChatProvider(4).notifier).ask('Until when?');
      expect(await pastChats(container), hasLength(2));

      await container.read(chatHistoryProvider.notifier).deleteAll();
      await pumpEventQueue();

      expect(await pastChats(container), isEmpty);
      expect(history.records, isEmpty);
      expect(container.read(archiveChatProvider).messages, isEmpty);
      expect(container.read(documentChatProvider(4)).messages, isEmpty);
    },
  );

  test('disconnecting deletes all chat history', () async {
    final container = await start();
    answerWith('40 EUR.');
    await container.read(archiveChatProvider.notifier).ask('Water costs?');

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(history.records, isEmpty);
    expect(history.clears, 1);
    expect(await pastChats(container), isEmpty);
  });

  test('a new Archive Chat started while the history is still loading '
      'keeps both chats', () async {
    final loaded = Completer<void>();
    history = _BlockingReadChatHistoryStore(loaded);
    final pinned = DateTime(2026, 11, 26, 9, 30);
    final container = await start(clock: FakeClock()..now = pinned);
    final chat = container.read(archiveChatProvider.notifier);
    answerWith('40 EUR.');
    final first = chat.ask('Water costs?');
    await pumpEventQueue();
    expect(
      container.read(archiveChatProvider).messages.last.state,
      AnswerState.complete,
    );

    await chat.startNew();
    loaded.complete();
    await first;
    answerWith('Until 2027.');
    await chat.ask('When does the lease end?');

    final chats = await pastChats(container);
    expect(
      chats.map((c) => c.title),
      unorderedEquals(['Water costs?', 'When does the lease end?']),
    );
    expect(history.records, hasLength(2));
  });

  test('saved chat key and timestamp come from nowProvider and do not collide '
      'when the clock has not moved', () async {
    final pinned = DateTime(2026, 11, 26, 9, 30);
    final clock = FakeClock()..now = pinned;
    final container = await start(clock: clock);
    final chat = container.read(archiveChatProvider.notifier);

    answerWith('40 EUR.');
    await chat.ask('Water costs?');
    await chat.startNew();
    answerWith('Until 2027.');
    await chat.ask('When does the lease end?');

    final chats = await pastChats(container);
    expect(chats, hasLength(2));
    expect(chats.map((c) => c.updatedAt), [pinned, pinned]);
    expect(
      chats.map((c) => c.key.id),
      unorderedEquals([
        'archive-${pinned.microsecondsSinceEpoch}',
        'archive-${pinned.microsecondsSinceEpoch + 1}',
      ]),
    );
  });

  test('a new Archive Chat after a restart avoids colliding with stored keys '
      'at the same timestamp', () async {
    final pinned = DateTime(2026, 11, 26, 9, 30);
    final first = await start(clock: FakeClock()..now = pinned);
    answerWith('40 EUR.');
    await first.read(archiveChatProvider.notifier).ask('Water costs?');
    first.dispose();

    final restarted = await start(clock: FakeClock()..now = pinned);
    answerWith('Until 2027.');
    await restarted
        .read(archiveChatProvider.notifier)
        .ask('When does the lease end?');

    final chats = await pastChats(restarted);
    expect(chats, hasLength(2));
    expect(
      chats.map((c) => c.title),
      unorderedEquals(['Water costs?', 'When does the lease end?']),
    );
  });

  test(
    'delete runs inside _serially so an in-flight save cannot restore it',
    () async {
      final writeGate = Completer<void>();
      final store = _BlockingWriteChatHistoryStore(writeGate);
      final container = testContainer(
        instance: instance,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
          ),
        ),
        history: store,
      );
      await container.read(connectionControllerProvider.future);
      await container.read(chatHistoryProvider.future);

      final chat = SavedChat(
        key: const DocumentChatKey(7),
        updatedAt: DateTime(2026, 6, 1),
        messages: const [],
      );
      final controller = container.read(chatHistoryProvider.notifier);

      final saveFuture = controller.save(chat);
      final deleteFuture = controller.delete(chat.key);

      // Complete the blocked save; delete must run after it and leave the list empty.
      writeGate.complete();
      await Future.wait([saveFuture, deleteFuture]);

      expect(container.read(chatHistoryProvider).value, isEmpty);
      expect(await store.readAll(), isEmpty);
    },
  );

  test('a chat that cannot be stored is logged without its content, and the '
      'conversation goes on', () async {
    final store = _FailingWriteChatHistoryStore();
    history = store;
    final logs = FakeAppLogStore();
    final container = await start(logs: logs);
    final chat = container.read(archiveChatProvider.notifier);

    answerWith('Secret answer');
    await chat.ask('Secret question');
    await pumpEventQueue();

    final entry = logs.entries.singleWhere((e) => e.tag == 'chat');
    expect(entry.level, AppLogLevel.warning);
    expect(entry.message, 'Could not keep the chat on the device');
    expect(entry.detail, 'FileSystemException (OS error 28)');
    expect(history.records, isEmpty);

    store.fails = false;
    answerWith('Second answer');
    await chat.ask('Second question');

    expect(texts(container.read(archiveChatProvider)), [
      'Secret question',
      'Secret answer',
      'Second question',
      'Second answer',
    ]);
    // The next save that works keeps the whole conversation.
    expect((await pastChats(container)).single.messages, hasLength(4));
    expect(history.records, hasLength(1));
  });

  group('switching Accounts', () {
    late FakeAccountStores accountStores;

    setUp(() => accountStores = FakeAccountStores());

    /// Starts with anna's Account and signs in as alex alongside it, so
    /// alex's Account is active.
    Future<ProviderContainer> withSecondAccount() async {
      final container = testContainer(
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
        accountStores: accountStores,
      );
      await container.read(connectionControllerProvider.future);
      await signInWithPassword(
        container,
        settings: ConnectionSettings(InstanceUrl.parse(FakeInstance.baseUrl)),
        username: FakeInstance.validUsername,
        password: FakeInstance.validPassword,
      );
      container.listen(chatHistoryProvider, (_, _) {});
      await container.read(chatHistoryProvider.future);
      return container;
    }

    String activeAccountId(ProviderContainer c) =>
        c.read(activeAccountIdProvider);

    final chat = SavedChat(
      key: const DocumentChatKey(7),
      updatedAt: DateTime(2026, 12, 7),
      messages: [
        ChatMessage.question('Until when?'),
        const ChatMessage.answer(text: '2027.', state: AnswerState.complete),
      ],
    );

    test('undoing a delete after a switch does not write the chat into the '
        "other Account's history", () async {
      final container = await withSecondAccount();
      final alex = activeAccountId(container);
      // The notifier the "Chat deleted" snackbar keeps for its Undo.
      final history = container.read(chatHistoryProvider.notifier);
      await history.save(chat);
      final undo = await history.deleteWithUndo(chat);

      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount(Account.legacyId);
      await container.read(chatHistoryProvider.future);
      await undo();
      await pumpEventQueue();

      expect(accountStores.historyOf(Account.legacyId).records, isEmpty);
      expect(await container.read(chatHistoryProvider.future), isEmpty);
      expect(accountStores.historyOf(alex).records, isEmpty);
    });

    test("a save queued before a switch does not reach the other Account's "
        'store', () async {
      final writeGate = Completer<void>();
      accountStores = _BlockingAccountStores(writeGate);
      final container = await withSecondAccount();
      final alex = activeAccountId(container);
      final history = container.read(chatHistoryProvider.notifier);

      // The first save waits for its write; the second is queued behind it.
      final blocked = history.save(chat);
      final queued = history.save(
        SavedChat(
          key: const DocumentChatKey(8),
          updatedAt: DateTime(2026, 12, 7),
          messages: chat.messages,
        ),
      );
      await pumpEventQueue();
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount(Account.legacyId);
      writeGate.complete();
      await Future.wait([blocked, queued]);
      await pumpEventQueue();

      expect(accountStores.historyOf(Account.legacyId).records, isEmpty);
      expect(await container.read(chatHistoryProvider.future), isEmpty);
      expect(accountStores.historyOf(alex).records.keys, [chat.key.id]);
    });

    test('a chat deleted after the switch is gone from the list when the user '
        'comes back before the device forgot it', () async {
      final container = await withSecondAccount();
      final alex = activeAccountId(container);
      final store = _BlockingDeleteChatHistoryStore();
      accountStores.histories[alex] = store;
      container.invalidate(chatHistoryStoreForAccountProvider(alex));
      container.listen(chatHistoryProvider, (_, _) {});
      final history = container.read(chatHistoryProvider.notifier);
      await history.save(chat);
      final work = container.read(Provider((ref) => AccountWork.start(ref)));
      final connection = container.read(connectionControllerProvider.notifier);

      await connection.switchAccount(Account.legacyId);
      await container.read(chatHistoryProvider.future);
      final deleting = history.delete(chat.key, work: work);
      await pumpEventQueue();
      await connection.switchAccount(alex);
      expect(await container.read(chatHistoryProvider.future), hasLength(1));
      store.gate.complete();
      await deleting;

      expect(store.records, isEmpty);
      expect(container.read(chatHistoryProvider).value, isEmpty);
    });

    test('a save that runs while the user signs out leaves nothing on the '
        'device', () async {
      final writeGate = Completer<void>();
      accountStores = _BlockingAccountStores(writeGate);
      final container = await withSecondAccount();
      final alex = activeAccountId(container);

      final saving = container.read(chatHistoryProvider.notifier).save(chat);
      await pumpEventQueue();
      final signingOut = container
          .read(connectionControllerProvider.notifier)
          .disconnect();
      await pumpEventQueue();
      writeGate.complete();
      await Future.wait([saving, signingOut]);

      expect(accountStores.historyOf(alex).records, isEmpty);
    });

    test('a new chat answered while the history loads does not reach the '
        "other Account's history after a switch", () async {
      final container = await withSecondAccount();
      final alex = activeAccountId(container);
      container.listen(archiveChatProvider, (_, _) {});
      // The history of alex's Account loads again and does not finish.
      final loaded = Completer<void>();
      accountStores.histories[alex] = _BlockingReadChatHistoryStore(loaded);
      container.invalidate(chatHistoryStoreForAccountProvider(alex));
      await pumpEventQueue();

      answerWith('40 EUR.');
      final asked = container
          .read(archiveChatProvider.notifier)
          .ask('Water costs?');
      await pumpEventQueue();
      expect(
        container.read(archiveChatProvider).messages.last.state,
        AnswerState.complete,
      );
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount(Account.legacyId);
      await container.read(chatHistoryProvider.future);
      loaded.complete();
      await asked;
      await pumpEventQueue();

      expect(accountStores.historyOf(Account.legacyId).records, isEmpty);
      expect(await container.read(chatHistoryProvider.future), isEmpty);
    });
  });
}

/// Account stores whose chat history for any Account but the first waits
/// for [writeGate] before it writes.
class _BlockingAccountStores extends FakeAccountStores {
  _BlockingAccountStores(this.writeGate);

  final Completer<void> writeGate;

  @override
  FakeChatHistoryStore historyOf(String accountId) => histories.putIfAbsent(
    accountId,
    () => accountId == Account.legacyId
        ? FakeChatHistoryStore()
        : _BlockingWriteChatHistoryStore(writeGate),
  );
}

/// Fails every write like a full disk, naming a path and the record, while
/// [fails].
class _FailingWriteChatHistoryStore extends FakeChatHistoryStore {
  bool fails = true;

  @override
  Future<void> write(String id, String record) async {
    if (fails) {
      throw FileSystemException(
        'Cannot write $record',
        '/data/chat_history/$id.json',
        const OSError('No space left on device', 28),
      );
    }
    await super.write(id, record);
  }
}

class _BlockingWriteChatHistoryStore extends FakeChatHistoryStore {
  _BlockingWriteChatHistoryStore(this._writeGate);

  final Completer<void> _writeGate;

  @override
  Future<void> write(String id, String record) async {
    await _writeGate.future;
    await super.write(id, record);
  }
}

class _BlockingReadChatHistoryStore extends FakeChatHistoryStore {
  _BlockingReadChatHistoryStore(this._readGate);

  final Completer<void> _readGate;

  @override
  Future<List<String>> readAll() async {
    await _readGate.future;
    return super.readAll();
  }
}

/// A chat history whose [delete] waits for [gate].
class _BlockingDeleteChatHistoryStore extends FakeChatHistoryStore {
  final gate = Completer<void>();

  @override
  Future<void> delete(String id) async {
    await gate.future;
    await super.delete(id);
  }
}
