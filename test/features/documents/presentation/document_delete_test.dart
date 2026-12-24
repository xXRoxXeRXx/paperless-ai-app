import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';
import 'package:paperless_ai/features/documents/presentation/document_delete.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_multiselect.dart';
import 'package:paperless_ai/features/documents/presentation/document_selection.dart';

import '../../../support/fake_account_stores.dart';
import '../../../support/fake_chat_history_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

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

  List<String> deleteRequests() => [
    for (final r in instance.requests)
      if (r.method == 'DELETE') r.uri.path,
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

  group('switching the Account while the first of two deletes runs', () {
    const otherKey = 'pai_efgh5678_S3cretS3cretS3cretS3cret';
    late FakeAccountStores stores;
    late Completer<void> firstDelete;

    /// Documents 1 and 2 are pinned and chatted about in both Accounts.
    Future<ProviderContainer> twoAccounts() async {
      instance =
          FakeInstance(
              keys: const {
                FakeInstance.validKey: FakeApiKey(),
                otherKey: FakeApiKey(),
              },
            )
            ..documents = const [
              FakeDocument(1, title: 'Contract'),
              FakeDocument(2, title: 'Receipt'),
              FakeDocument(3, title: 'Invoice'),
            ];
      firstDelete = Completer<void>();
      instance.holdRequest = (r) =>
          r.method == 'DELETE' && r.uri.path == '/api/documents/1'
          ? firstDelete.future
          : null;
      stores = FakeAccountStores();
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
      Account account(String id, String key) => Account(
        id: id,
        credentials: Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: key,
        ),
        username: id,
      );
      final container = testContainer(
        instance: instance,
        accountStores: stores,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [
              account('a1', FakeInstance.validKey),
              account('b2', otherKey),
            ],
            activeId: 'a1',
          ),
      );
      await container.read(connectionControllerProvider.future);
      container.listen(documentListProvider, (_, _) {});
      container.listen(documentMultiselectProvider, (_, _) {});
      await container.read(documentListProvider.future);
      return container;
    }

    /// Without the app's check whether the API Key may delete at all.
    List<String> documentDeletes() => [
      for (final path in deleteRequests())
        if (path != '/api/documents/-1') path,
    ];

    Future<void> switchThenAnswer(ProviderContainer container) async {
      await pumpEventQueue();
      expect(documentDeletes(), ['/api/documents/1']);
      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');
      container.read(documentSelectionProvider.notifier).open(1);
      firstDelete.complete();
    }

    test(
      'deletes nothing more and leaves the other Account as it is',
      () async {
        final container = await twoAccounts();
        container.listen(documentSelectionProvider, (_, _) {});

        final pending = container.read(documentDeleterProvider).deleteAll([
          1,
          2,
        ]);
        await switchThenAnswer(container);
        final result = await pending;

        expect(documentDeletes(), ['/api/documents/1']);
        expect(result.failed, contains(2));
        expect(container.read(documentSelectionProvider), 1);
        expect(stores.pinnedDocumentsOf('b2').entries.keys, [1, 2]);
        expect(stores.historyOf('b2').records.keys, [
          'document-1',
          'document-2',
        ]);
      },
    );

    test('selects no Document in the other Account', () async {
      final container = await twoAccounts();
      final multiselect = container.read(documentMultiselectProvider.notifier)
        ..selectAll([1, 2]);

      final pending = multiselect.deleteSelected();
      await switchThenAnswer(container);

      expect(await pending, isNull);
      expect(container.read(documentMultiselectProvider).isActive, isFalse);
    });
  });
}

/// A device whose chat history cannot delete anything.
class _UndeletableChatHistoryStore extends FakeChatHistoryStore {
  @override
  Future<void> delete(String id) async => throw StateError('disk full');
}
