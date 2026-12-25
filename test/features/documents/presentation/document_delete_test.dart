import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show VoidCallback;
import 'package:paperless_ai/app/app_messenger.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/connection/connection_value.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/upload/account_data_guard.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/documents/presentation/document_delete.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_multiselect.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../../support/fake_account_stores.dart';
import '../../../support/fake_chat_history_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

/// What a request running at the Account switch ends with.
final _connectionClosed = DioException.connectionError(
  requestOptions: RequestOptions(),
  reason: 'Connection closed before full header was received',
  error: const HttpException('Connection closed'),
);

/// Keeps the messages instead of showing them.
class _RecordingMessenger extends AppMessenger {
  final messages = <String>[];

  @override
  void show(
    String Function(AppLocalizations l10n) message, {
    String Function(AppLocalizations l10n)? actionLabel,
    VoidCallback? onAction,
    bool waitForCurrent = false,
  }) => messages.add(message(AppLocalizationsEn()));
}

void main() {
  late FakeInstance instance;
  late FakeChatHistoryStore history;

  Future<ProviderContainer> connected({int? pageSize}) async {
    final container = testContainer(
      instance: instance,
      history: history,
      overrides: [
        if (pageSize != null)
          documentPageSizeProvider.overrideWithValue(pageSize),
      ],
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );
    await container.read(connectionControllerProvider.future);
    // Keep the list and the opened Document alive, as the screen does.
    container.listen(documentListProvider, (_, _) {});
    container.listen(documentSelectionProvider, (_, _) {});
    await container.read(documentListProvider.future);
    return container;
  }

  List<int> listedIds(ProviderContainer container) => [
    for (final row in container.read(documentListProvider).value!.items) row.id,
  ];

  void keepDocumentChat(int id) {
    final chat = SavedChat(
      key: DocumentChatKey(id),
      updatedAt: DateTime(2026, 10, 5),
      messages: const [ChatMessage.question('What is this?')],
    );
    history.records[chat.key.id] = chat.encode();
  }

  /// Without the app's check whether the API Key may delete at all.
  List<String> deleteRequests() => [
    for (final r in instance.requests)
      if (r.method == 'DELETE' && r.uri.path != '/api/documents/-1') r.uri.path,
  ];

  setUp(() {
    instance = FakeInstance()
      ..documents = const [
        FakeDocument(1, title: 'Contract'),
        FakeDocument(2, title: 'Receipt'),
        FakeDocument(3, title: 'Invoice'),
      ];
    history = FakeChatHistoryStore();
  });

  group('deleting one Document', () {
    test('while the next page loads, it does not come back with it', () async {
      final container = await connected(pageSize: 2);
      expect(listedIds(container), [1, 2]);
      final pageGate = Completer<void>();
      instance.holdRequest = (request) =>
          request.method == 'GET' && request.uri.path == '/api/documents'
          ? pageGate.future
          : null;
      final loading = container.read(documentListProvider.notifier).loadMore();

      await container.read(documentDeleterProvider).delete(2);
      pageGate.complete();
      await loading;

      expect(listedIds(container), [1, 3]);
    });

    test('deletes it on the Instance, removes it from the list, closes it '
        'when open and forgets its Document Chat', () async {
      keepDocumentChat(2);
      final container = await connected();
      container.read(documentSelectionProvider.notifier).open(2);

      final outcome = await container.read(documentDeleterProvider).delete(2);

      expect(outcome, isA<DocumentDeleted>());
      expect(deleteRequests(), ['/api/documents/2']);
      expect(listedIds(container), [1, 3]);
      expect(container.read(documentSelectionProvider), isNull);
      expect(history.records.containsKey('document-2'), isFalse);
    });

    test('a refused delete keeps the Document, its selection and its '
        'Document Chat and returns the error', () async {
      instance.failRequest = (r) => r.method == 'DELETE' ? 500 : null;
      keepDocumentChat(2);
      final container = await connected();
      container.read(documentSelectionProvider.notifier).open(2);

      final outcome = await container.read(documentDeleterProvider).delete(2);

      expect(outcome, isA<DocumentDeleteFailed>());
      expect(listedIds(container), [1, 2, 3]);
      expect(container.read(documentSelectionProvider), 2);
      expect(history.records.containsKey('document-2'), isTrue);
    });
    test('a Document Chat the device cannot forget does not turn the '
        'delete into an error', () async {
      history = _UndeletableChatHistoryStore();
      keepDocumentChat(2);
      final container = await connected();

      final outcome = await container.read(documentDeleterProvider).delete(2);

      expect(outcome, isA<DocumentDeleted>());
      expect(listedIds(container), [1, 3]);
    });

    test('without a connection nothing is deleted and the failure is '
        'returned', () async {
      final container = testContainer(instance: instance, history: history);

      final deleter = container.read(documentDeleterProvider);
      final single = await deleter.delete(2);
      final batch = await deleter.deleteAll([1, 2]);

      expect(single, isA<DocumentDeleteFailed>());
      expect(batch.deleted, isEmpty);
      expect(batch.failed, [1, 2]);
      expect(deleteRequests(), isEmpty);
    });
  });

  group('deleting several Documents', () {
    test('a failure does not stop the rest: succeeded Documents are removed '
        'and the failed ones reported', () async {
      instance.failRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/documents/2' ? 500 : null;
      keepDocumentChat(1);
      keepDocumentChat(2);
      final container = await connected();

      final result = await container.read(documentDeleterProvider).deleteAll([
        1,
        2,
        3,
      ]);

      expect(deleteRequests(), [
        '/api/documents/1',
        '/api/documents/2',
        '/api/documents/3',
      ]);
      expect(result.deleted, [1, 3]);
      expect(result.failed, [2]);
      expect(result.lastError, isNotNull);
      expect(listedIds(container), [2]);
      expect(history.records.keys, ['document-2']);
    });
  });

  group('deleting the multiselected Documents', () {
    Future<ProviderContainer> selecting(List<int> ids) async {
      final container = await connected();
      container.listen(documentMultiselectProvider, (_, _) {});
      container.read(documentMultiselectProvider.notifier).selectAll(ids);
      return container;
    }

    test('ignores input while deleting and exits multiselect when all '
        'succeed', () async {
      final container = await selecting([1, 3]);
      final multiselect = container.read(documentMultiselectProvider.notifier);

      final pending = multiselect.deleteSelected();
      expect(container.read(documentMultiselectProvider).isDeleting, isTrue);
      multiselect.toggle(2);
      multiselect.clear();
      expect(container.read(documentMultiselectProvider).selectedIds, {1, 3});
      final result = await pending;

      expect(result!.deleted, [1, 3]);
      final state = container.read(documentMultiselectProvider);
      expect(state.isDeleting, isFalse);
      expect(state.isActive, isFalse);
      expect(listedIds(container), [2]);
    });

    test('keeps only the failed Documents selected', () async {
      instance.failRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/documents/3' ? 500 : null;
      final container = await selecting([1, 3]);

      final result = await container
          .read(documentMultiselectProvider.notifier)
          .deleteSelected();

      expect(result!.failed, [3]);
      final state = container.read(documentMultiselectProvider);
      expect(state.isDeleting, isFalse);
      expect(state.selectedIds, {3});
    });

    test('does nothing without a selection', () async {
      final container = await selecting([]);

      final result = await container
          .read(documentMultiselectProvider.notifier)
          .deleteSelected();

      expect(result, isNull);
      expect(deleteRequests(), isEmpty);
    });
  });

  group('leaving the Account while the first of two deletes runs', () {
    late FakeAccountStores stores;
    late InProcessAppLocks locks;
    late Completer<void> firstDelete;
    late _RecordingMessenger messenger;

    const documents = [
      FakeDocument(1, title: 'Contract'),
      FakeDocument(2, title: 'Receipt'),
      FakeDocument(3, title: 'Invoice'),
    ];

    /// Documents 1 and 2 are pinned and chatted about in both Accounts.
    Future<ProviderContainer> twoAccounts() async {
      instance = FakeInstance(
        keys: const {
          FakeInstance.validKey: FakeApiKey(username: 'anna'),
          fakeBobApiKey: FakeApiKey(username: 'bob'),
        },
      )..documents = documents;
      firstDelete = Completer<void>();
      instance.holdRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/documents/1'
          ? firstDelete.future
          : null;
      stores = FakeAccountStores();
      locks = InProcessAppLocks();
      messenger = _RecordingMessenger();
      for (final account in ['a1', 'b2']) {
        history = stores.historyOf(account);
        for (final id in [1, 2]) {
          keepDocumentChat(id);
          stores.pinnedDocumentsOf(account).entries[id] = PinnedDocument(
            documentId: id,
            title: 'Pinned in $account',
            pinnedAt: DateTime.utc(2026, 12),
          );
        }
      }
      final container = testContainer(
        instance: instance,
        accountStores: stores,
        locks: locks,
        store: twoAccountsStore(),
        overrides: [appMessengerProvider.overrideWithValue(messenger)],
      );
      await container.read(connectionControllerProvider.future);
      container.listen(documentListProvider, (_, _) {});
      container.listen(documentMultiselectProvider, (_, _) {});
      container.listen(documentSelectionProvider, (_, _) {});
      container.listen(pinnedDocumentsProvider, (_, _) {});
      await container.read(documentListProvider.future);
      return container;
    }

    Future<void> switchTo(ProviderContainer container, String id) async {
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount(id);
      await pumpEventQueue();
    }

    /// Switches to Bob's Account, where Document 1 is another one that still
    /// exists, and opens and selects it there.
    Future<void> switchToBob(ProviderContainer container) async {
      await pumpEventQueue();
      expect(deleteRequests(), ['/api/documents/1']);
      instance.documents = documents;
      await switchTo(container, 'b2');
      container.read(documentSelectionProvider.notifier).open(1);
      container.read(documentMultiselectProvider.notifier).selectAll([1, 3]);
      await container.read(documentListProvider.future);
      await container.read(pinnedDocumentsProvider.future);
    }

    void expectBobUntouched(ProviderContainer container) {
      expect(listedIds(container), [1, 2, 3]);
      expect(container.read(documentSelectionProvider), 1);
      expect(container.read(documentMultiselectProvider).selectedIds, {1, 3});
      expect(
        container.read(pinnedDocumentsProvider).value!.map((p) => p.documentId),
        unorderedEquals([1, 2]),
      );
      expect(stores.pinnedDocumentsOf('b2').entries.keys, [1, 2]);
      expect(stores.historyOf('b2').records.keys, ['document-1', 'document-2']);
    }

    test('a Document confirmed as deleted after the switch loses its pin and '
        'Document Chat in its own Account; nothing changes in the other '
        'one', () async {
      final container = await twoAccounts();

      final pending = container.read(documentDeleterProvider).deleteAll([1, 2]);
      await switchToBob(container);
      firstDelete.complete();
      final result = await pending;
      await pumpEventQueue();

      expect(deleteRequests(), ['/api/documents/1']);
      expect(result.cutOff, isTrue);
      expect(result.deleted, [1]);
      expect(result.failed, isEmpty);
      expect(result.unknown, isEmpty);
      expect(result.notAttempted, [2]);
      expect(stores.pinnedDocumentsOf('a1').entries.keys, [2]);
      expect(stores.historyOf('a1').records.keys, ['document-2']);
      expectBobUntouched(container);
      expect(messenger.messages, [
        'Deleting in anna stopped: 1 of 2 documents deleted.',
      ]);
    });

    test('a request without an answer is told as unknown', () async {
      final container = await twoAccounts();

      final pending = container.read(documentDeleterProvider).deleteAll([1, 2]);
      await switchToBob(container);
      firstDelete.completeError(_connectionClosed);
      final result = await pending;
      await pumpEventQueue();

      expect(result.deleted, isEmpty);
      expect(result.failed, isEmpty);
      expect(result.unknown, [1]);
      expect(result.notAttempted, [2]);
      expect(stores.pinnedDocumentsOf('a1').entries.keys, [1, 2]);
      expectBobUntouched(container);
      expect(messenger.messages, [
        'Deleting in anna stopped. At least 0 of 2 documents were deleted; '
            'check the rest there.',
      ]);
    });

    test('a refusal that still came is an answer', () async {
      final container = await twoAccounts();
      // The Instance answers 404.
      instance.holdRequest = (r) =>
          r.uri.path == '/api/documents/99' ? firstDelete.future : null;

      final pending = container.read(documentDeleterProvider).deleteAll([
        99,
        2,
      ]);
      await pumpEventQueue();
      await switchTo(container, 'b2');
      firstDelete.complete();
      final result = await pending;

      expect(result.failed, [99]);
      expect(result.notAttempted, [2]);
      expect(messenger.messages, [
        'Deleting in anna stopped: 0 of 2 documents deleted.',
      ]);
    });

    test('a single Document is told once, unless it is deleted', () async {
      final container = await twoAccounts();
      final pending = container.read(documentDeleterProvider).delete(1);
      await switchToBob(container);
      firstDelete.completeError(_connectionClosed);

      expect(await pending, isA<DocumentDeleteCutOff>());
      expect(messenger.messages, [
        'The document in anna may not have been deleted; check it there.',
      ]);
    });

    test('nothing is told when every Document is deleted', () async {
      final container = await twoAccounts();
      final pending = container.read(documentDeleterProvider).delete(1);
      await switchToBob(container);
      firstDelete.complete();

      expect(await pending, isA<DocumentDeleteCutOff>());
      await pumpEventQueue();
      expect(messenger.messages, isEmpty);
      expect(stores.pinnedDocumentsOf('a1').entries.keys, [2]);
      expectBobUntouched(container);
    });

    test('the multiselect ends without touching the selection of the other '
        'Account', () async {
      final container = await twoAccounts();
      final multiselect = container.read(documentMultiselectProvider.notifier)
        ..selectAll([1, 2]);

      final pending = multiselect.deleteSelected();
      await switchToBob(container);
      firstDelete.complete();

      expect(await pending, isNull);
      expectBobUntouched(container);
    });

    test('back in the Account the deleted Document leaves the views, but '
        'nothing more is deleted', () async {
      final container = await twoAccounts();
      final multiselect = container.read(documentMultiselectProvider.notifier)
        ..selectAll([1, 2]);

      final pending = multiselect.deleteSelected();
      await switchToBob(container);
      await switchTo(container, 'a1');
      await container.read(documentListProvider.future);
      await container.read(pinnedDocumentsProvider.future);
      firstDelete.complete();

      expect(await pending, isNull);
      await pumpEventQueue();
      expect(deleteRequests(), ['/api/documents/1']);
      expect(listedIds(container), [2, 3]);
      expect(container.read(documentMultiselectProvider).isActive, isFalse);
      expect(
        container.read(pinnedDocumentsProvider).value!.map((p) => p.documentId),
        [2],
      );
      expect(messenger.messages, hasLength(1));
    });

    test('back while the list still loads, it never shows the Documents of '
        'the other Account', () async {
      final container = await twoAccounts();
      final pending = container.read(documentDeleterProvider).deleteAll([1]);
      await pumpEventQueue();
      instance.documents = const [
        FakeDocument(1, title: 'Of Bob'),
        FakeDocument(9, title: 'Of Bob, too'),
      ];
      await switchTo(container, 'b2');
      await container.read(documentListProvider.future);
      expect(listedIds(container), [1, 9]);

      // Anna's list is on its way when the delete is confirmed.
      instance.documents = documents.sublist(1);
      final page = Completer<void>();
      instance.holdRequest = (r) =>
          r.method == 'GET' && r.uri.path == '/api/documents'
          ? page.future
          : null;
      final shown = <List<int>>[];
      container.listen(documentListProvider, (_, list) {
        if (list.currentValue case final loaded?) {
          shown.add([for (final row in loaded.items) row.id]);
        }
      });
      await switchTo(container, 'a1');
      firstDelete.complete();
      await pending;
      await pumpEventQueue();
      page.complete();
      await pumpEventQueue();

      expect(shown, isNotEmpty);
      expect(shown, everyElement([2, 3]));
    });

    test('nothing is told or written once the Account is signed out', () async {
      final container = await twoAccounts();
      final pending = container.read(documentDeleterProvider).deleteAll([1, 2]);
      await pumpEventQueue();

      await container.read(connectionControllerProvider.notifier).disconnect();
      firstDelete.complete();
      final result = await pending;
      await pumpEventQueue();

      expect(result.cutOff, isTrue);
      expect(messenger.messages, isEmpty);
      expect(stores.pinnedDocumentsOf('a1').entries, isEmpty);
      expect(stores.historyOf('a1').records, isEmpty);
      expect(stores.pinnedDocumentsOf('b2').entries.keys, [1, 2]);
    });

    test('does not wait for a background run that holds the data of the '
        'Account', () async {
      final container = await twoAccounts();
      firstDelete.complete();
      final staging = Completer<void>();
      final run = locks.hold(accountDataLock('a1'), () => staging.future);

      final result = await container.read(documentDeleterProvider).deleteAll([
        1,
        2,
      ]);

      expect(result.allSucceeded, isTrue);
      expect(listedIds(container), [3]);
      expect(stores.pinnedDocumentsOf('a1').entries, isEmpty);
      expect(stores.historyOf('a1').records, isEmpty);
      staging.complete();
      await run;
    });
  });
}

/// A device whose chat history cannot delete anything.
class _UndeletableChatHistoryStore extends FakeChatHistoryStore {
  @override
  Future<void> delete(String id) async => throw StateError('disk full');
}
