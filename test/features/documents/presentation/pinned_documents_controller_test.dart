import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/features/documents/presentation/document_delete.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/documents/presentation/pinned_documents_controller.dart';

import '../../../support/fake_account_stores.dart';
import '../../../support/fake_app_cache.dart';
import '../../../support/fake_app_lock.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_pinned_documents_store.dart';
import '../../../support/test_container.dart';

void main() {
  test('pinning saves metadata, file and thumbnail offline, and unpinning removes them', () async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(42, title: 'Passport', mimeType: 'image/png'),
      ];
    final pinnedStore = FakePinnedDocumentsStore();
    final clock = FakeClock()..now = DateTime.utc(2026, 11, 20, 12);
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      pinnedDocuments: pinnedStore,
      clock: clock,
    );
    await container.read(connectionControllerProvider.future);
    expect(await container.read(pinnedDocumentsProvider.future), isEmpty);

    final outcome = await container
        .read(pinnedDocumentsProvider.notifier)
        .pin(42, title: 'Passport', correspondent: 'City Hall');

    expect(outcome, PinOutcome.pinned);
    final pinned = await container.read(pinnedDocumentsProvider.future);
    expect(pinned.map((d) => d.documentId), [42]);
    expect(pinned.single.title, 'Passport');
    expect(pinned.single.correspondent, 'City Hall');
    expect(container.read(isDocumentPinnedProvider(42)), isTrue);
    expect(pinnedStore.files[42], isNotNull);
    expect(pinnedStore.thumbnails[42], isNotNull);

    await container.read(pinnedDocumentsProvider.notifier).unpin(42);

    expect(await container.read(pinnedDocumentsProvider.future), isEmpty);
    expect(container.read(isDocumentPinnedProvider(42)), isFalse);
    expect(pinnedStore.files[42], isNull);
    expect(pinnedStore.thumbnails[42], isNull);
  });

  test('pinning returns failed and leaves state unchanged when file download fails', () async {
    final instance = FakeInstance()
      ..documents = const [FakeDocument(5, title: 'Contract')]
      ..failRequest = (request) =>
          request.uri.path == '/api/documents/5/file' ? 500 : null;
    final pinnedStore = FakePinnedDocumentsStore();
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      pinnedDocuments: pinnedStore,
    );
    await container.read(connectionControllerProvider.future);

    final outcome = await container
        .read(pinnedDocumentsProvider.notifier)
        .pin(5, title: 'Contract');

    expect(outcome, PinOutcome.failed);
    expect(await container.read(pinnedDocumentsProvider.future), isEmpty);
    expect(pinnedStore.entries, isEmpty);
  });

  test('pinned Document file and thumbnail remain readable offline even after AppCache is cleared', () async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(9, title: 'Insurance', mimeType: 'image/png'),
      ];
    final cache = FakeAppCache();
    final pinnedStore = FakePinnedDocumentsStore();
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      cache: cache,
      pinnedDocuments: pinnedStore,
    );
    await container.read(connectionControllerProvider.future);

    final outcome = await container
        .read(pinnedDocumentsProvider.notifier)
        .pin(9, title: 'Insurance');
    expect(outcome, PinOutcome.pinned);

    // Simulate OS cache eviction and loss of network connectivity.
    await cache.clear();
    instance.failRequest = (_) => 503;

    final file = await container.read(documentFileProvider(9).future);
    final thumb = await container.read(documentThumbnailProvider(9).future);

    expect(file.bytes, isNotEmpty);
    expect(file.isImage, isTrue);
    expect(thumb, isNotEmpty);
  });

  test('deleting a pinned Document removes it from pinned Documents', () async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(12, title: 'Boarding pass', mimeType: 'image/png'),
      ];
    final pinnedStore = FakePinnedDocumentsStore();
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      pinnedDocuments: pinnedStore,
    );
    await container.read(connectionControllerProvider.future);

    await container
        .read(pinnedDocumentsProvider.notifier)
        .pin(12, title: 'Boarding pass');
    expect(container.read(isDocumentPinnedProvider(12)), isTrue);

    final outcome = await container.read(documentDeleterProvider).delete(12);
    expect(outcome, isA<DocumentDeleted>());
    await pumpEventQueue();
    expect(container.read(isDocumentPinnedProvider(12)), isFalse);
    expect(pinnedStore.entries, isEmpty);
    expect(pinnedStore.files, isEmpty);
  });

  test('signing out clears only that Account\'s pinned Documents', () async {
    final accountStores = FakeAccountStores();
    await accountStores
        .pinnedDocumentsOf('a1')
        .save(
          PinnedDocument(
            documentId: 1,
            title: 'First doc',
            pinnedAt: DateTime.utc(2026, 11, 20),
          ),
          fileBytes: Uint8List.fromList([1, 2, 3]),
        );
    await accountStores
        .pinnedDocumentsOf('b2')
        .save(
          PinnedDocument(
            documentId: 2,
            title: 'Second doc',
            pinnedAt: DateTime.utc(2026, 11, 21),
          ),
          fileBytes: Uint8List.fromList([4, 5, 6]),
        );

    final container = testContainer(
      instance: FakeInstance(),
      store: twoAccountsStore(),
      accountStores: accountStores,
    );
    await container.read(connectionControllerProvider.future);

    expect(
      (await container.read(pinnedDocumentsProvider.future))
          .map((d) => d.documentId),
      [1],
    );

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(accountStores.pinnedDocumentsOf('a1').entries, isEmpty);
    expect(accountStores.pinnedDocumentsOf('a1').files, isEmpty);
    expect(
      (await container.read(pinnedDocumentsProvider.future))
          .map((d) => d.documentId),
      [2],
    );
  });
}
