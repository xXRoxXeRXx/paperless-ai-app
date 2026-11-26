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
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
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
        documentPageSizeProvider.overrideWithValue(2),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionControllerProvider.future);
    // Keep the list alive between reads.
    container.listen(documentListProvider, (_, _) {});
    return container;
  }

  Future<DocumentListState> loaded(ProviderContainer container) =>
      container.read(documentListProvider.future);

  List<int> idsOf(DocumentListState state) => [
    for (final row in state.items) row.id,
  ];

  setUp(() {
    instance = FakeInstance()
      ..documents = [for (var id = 1; id <= 5; id++) FakeDocument(id)];
  });

  test('loads the first page', () async {
    final container = await connected();

    final state = await loaded(container);

    expect(idsOf(state), [1, 2]);
    expect(state.hasMore, isTrue);
  });

  test('loads more until the last page, then stops asking', () async {
    final container = await connected();
    await loaded(container);
    final list = container.read(documentListProvider.notifier);

    await list.loadMore();
    await list.loadMore();
    final requestsAtEnd = instance.requests.length;
    await list.loadMore();

    final state = container.read(documentListProvider).value!;
    expect(idsOf(state), [1, 2, 3, 4, 5]);
    expect(state.hasMore, isFalse);
    expect(instance.requests, hasLength(requestsAtEnd));
  });

  test('an empty archive is an empty last page', () async {
    instance.documents = const [];
    final container = await connected();

    final state = await loaded(container);

    expect(state.items, isEmpty);
    expect(state.hasMore, isFalse);
  });

  test('a failing first page is an error', () async {
    instance.serverErrorStatus = 503;
    final container = await connected();

    await expectLater(loaded(container), throwsA(isA<InternalError>()));
  });

  test(
    'a failing later page keeps the loaded rows and can be retried',
    () async {
      final container = await connected();
      await loaded(container);
      final list = container.read(documentListProvider.notifier);
      instance.failRequest = (r) =>
          r.uri.queryParameters.containsKey('cursor') ? 500 : null;

      await list.loadMore();

      var state = container.read(documentListProvider).value!;
      expect(idsOf(state), [1, 2]);
      expect(state.loadMoreError, isA<InternalError>());

      instance.failRequest = null;
      await list.loadMore();

      state = container.read(documentListProvider).value!;
      expect(idsOf(state), [1, 2, 3, 4]);
      expect(state.loadMoreError, isNull);
    },
  );

  test(
    'changing the sort reloads from the first page in the new order',
    () async {
      instance.documents = const [
        FakeDocument(1, title: 'Banana', created: '2026-01-01'),
        FakeDocument(2, title: 'Cherry', created: '2026-03-01'),
        FakeDocument(3, title: 'Apple', created: '2026-02-01'),
      ];
      final container = await connected();
      expect(idsOf(await loaded(container)), [2, 3]);

      container
          .read(documentQueryProvider.notifier)
          .setSort(
            const DocumentSort(DocumentSortField.title, descending: false),
          );

      expect(idsOf(await loaded(container)), [3, 1]);
      expect(instance.requests.last.uri.queryParameters['sort'], 'title');
      expect(
        instance.requests.last.uri.queryParameters.containsKey('cursor'),
        isFalse,
      );
    },
  );

  test('refresh shows Documents added since', () async {
    final container = await connected();
    await loaded(container);
    instance.documents = [const FakeDocument(9), ...instance.documents];

    await container.read(documentListProvider.notifier).refresh();

    expect(idsOf(container.read(documentListProvider).value!), [9, 1]);
  });

  test('a failing refresh keeps the loaded rows and reports why', () async {
    final container = await connected();
    await loaded(container);
    instance.failRequest = (r) => r.uri.path == '/api/documents' ? 503 : null;

    await container.read(documentListProvider.notifier).refresh();

    final state = container.read(documentListProvider);
    expect(state.hasError, isFalse);
    expect(idsOf(state.value!), [1, 2]);
    expect(state.value!.refreshError, isA<InternalError>());
  });

  test('Companion Mode page cursors never show a Document twice', () async {
    instance.archiveMode = FakeArchiveMode.paperless;
    final container = await connected();
    await loaded(container);
    // A new Document shifts every page by one, like in Paperless-ngx.
    instance.documents = [const FakeDocument(9), ...instance.documents];

    await container.read(documentListProvider.notifier).loadMore();

    final state = container.read(documentListProvider).value!;
    expect(idsOf(state), [1, 2, 3]);
    expect(instance.requests.last.uri.queryParameters['cursor'], 'p2');
  });
}
