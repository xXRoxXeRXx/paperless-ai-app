import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/install/install_marker.dart';
import 'package:paperless_ai/features/chat/data/chat_filters.dart';
import 'package:paperless_ai/features/chat/presentation/archive_chat_filters.dart';
import 'package:paperless_ai/features/chat/presentation/chat_controller.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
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
    container.listen(archiveChatFiltersProvider, (_, _) {});
    return container;
  }

  /// The `/api/rag/chat` requests the app sent.
  List<Map<Object?, Object?>> chatRequests() => [
    for (final r in instance.requests)
      if (r.uri.path == '/api/rag/chat') r.data as Map<Object?, Object?>,
  ];

  setUp(() => instance = FakeInstance());

  test(
    'without filters the question is sent without a filters field',
    () async {
      final container = await connected();

      await container.read(archiveChatProvider.notifier).ask('q');

      expect(chatRequests().single.containsKey('filters'), isFalse);
    },
  );

  test('the filters set are sent with the question', () async {
    final container = await connected();
    container
        .read(archiveChatFiltersProvider.notifier)
        .set(
          ChatFilters(
            created: DayRange(
              from: DateTime(2026, 1, 1),
              to: DateTime(2026, 3, 31),
            ),
            correspondent: 'City Water',
            documentType: 'Bill',
          ),
        );

    await container.read(archiveChatProvider.notifier).ask('q');

    expect(chatRequests().single['filters'], {
      'from': '2026-01-01',
      'to': '2026-03-31',
      'correspondent': 'City Water',
      'documentType': 'Bill',
    });
  });

  test('a filter changed during a chat applies to the next question', () async {
    final container = await connected();
    final chat = container.read(archiveChatProvider.notifier);
    await chat.ask('one');

    container
        .read(archiveChatFiltersProvider.notifier)
        .set(const ChatFilters(correspondent: 'City Power'));
    await chat.ask('two');

    expect(chatRequests().first.containsKey('filters'), isFalse);
    expect(chatRequests().last['filters'], {'correspondent': 'City Power'});
    expect(chatRequests().last['history'], hasLength(2));
  });

  test('an open-ended date range sends only its set end', () async {
    final container = await connected();
    container
        .read(archiveChatFiltersProvider.notifier)
        .set(ChatFilters(created: DayRange(from: DateTime(2025, 6, 1))));

    await container.read(archiveChatProvider.notifier).ask('q');

    expect(chatRequests().single['filters'], {'from': '2025-06-01'});
  });

  test('the filter choices come from the Instance', () async {
    instance.chatFilterCorrespondents = ['Allianz', 'City Power'];
    instance.chatFilterDocumentTypes = ['Contract', 'Invoice'];
    final container = await connected();

    final options = await container.read(
      archiveChatFilterOptionsProvider.future,
    );

    expect(options.correspondents, ['Allianz', 'City Power']);
    expect(options.documentTypes, ['Contract', 'Invoice']);
  });

  test('the filters start empty again on a new connection', () async {
    final container = await connected();
    container
        .read(archiveChatFiltersProvider.notifier)
        .set(const ChatFilters(documentType: 'Bill'));

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(container.read(archiveChatFiltersProvider).isEmpty, isTrue);
  });
}
