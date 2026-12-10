import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/home/presentation/recent_documents.dart';
import 'package:paperless_ai/features/trash/presentation/trash_controller.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

void main() {
  late FakeInstance instance;
  late FakeCredentialStore store;

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );
  final deletedAtMs = DateTime.utc(2026, 11, 20, 14, 30).millisecondsSinceEpoch;

  ProviderContainer makeContainer() =>
      testContainer(instance: instance, store: store);

  Future<void> connect(ProviderContainer container) async {
    await container.read(connectionControllerProvider.future);
  }

  setUp(() {
    instance = FakeInstance()
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Old Invoice', libraryId: 1),
          deletedAt: deletedAtMs,
          deletedBy: 'anna',
        ),
        FakeTrashedDocument(
          const FakeDocument(11, title: 'Draft Contract', libraryId: 1),
          deletedAt: deletedAtMs - 1000,
        ),
      ];
    store = FakeCredentialStore(credentials);
  });

  test('loads trashed Documents from the Instance', () async {
    final container = makeContainer();
    await connect(container);

    final items = (await container.read(trashProvider.future)).items;

    expect(items.map((d) => d.id), [10, 11]);
  });

  test('restore removes succeeded Documents locally and invalidates '
      'Document list and recent Documents', () async {
    final container = makeContainer();
    await connect(container);
    final trashSub = container.listen(trashProvider, (_, _) {});
    final listSub = container.listen(documentListProvider, (_, _) {});
    final recentSub = container.listen(recentDocumentsPageProvider, (_, _) {});
    addTearDown(trashSub.close);
    addTearDown(listSub.close);
    addTearDown(recentSub.close);

    await container.read(trashProvider.future);
    await container.read(documentListProvider.future);
    await container.read(recentDocumentsPageProvider.future);
    final docRequestsBefore = instance.requests
        .where((r) => r.uri.path == '/api/documents')
        .length;

    final outcome = await container.read(trashProvider.notifier).restore([10]);

    expect(outcome, isA<TrashActionCompleted>());
    expect((outcome as TrashActionCompleted).result.succeeded, [10]);
    expect(container.read(trashProvider).value?.items.map((d) => d.id), [11]);

    await container.read(documentListProvider.future);
    await container.read(recentDocumentsPageProvider.future);
    final docRequestsAfter = instance.requests
        .where((r) => r.uri.path == '/api/documents')
        .length;
    expect(docRequestsAfter, greaterThan(docRequestsBefore));
  });

  test(
    'purge keeps failed Documents in state and reports partial failure',
    () async {
      instance.failPurgeIds = {11};
      final container = makeContainer();
      await connect(container);
      final sub = container.listen(trashProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(trashProvider.future);

      final outcome = await container.read(trashProvider.notifier).purge([
        10,
        11,
      ]);

      expect(outcome, isA<TrashActionCompleted>());
      final result = (outcome as TrashActionCompleted).result;
      expect(result.succeeded, [10]);
      expect(result.failedIds, [11]);
      expect(container.read(trashProvider).value?.items.map((d) => d.id), [11]);
    },
  );

  test(
    'network error returns TrashActionFailed and leaves list intact',
    () async {
      final container = makeContainer();
      await connect(container);
      final sub = container.listen(trashProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(trashProvider.future);

      instance.networkFailure = FakeNetworkFailure.unreachable;
      final outcome = await container.read(trashProvider.notifier).restore([
        10,
      ]);

      expect(outcome, isA<TrashActionFailed>());
      expect((outcome as TrashActionFailed).error, isA<UnreachableError>());
      expect(container.read(trashProvider).value?.items.map((d) => d.id), [
        10,
        11,
      ]);
    },
  );

  test(
    'multiselect tracks selection and keeps only failed ids after action',
    () async {
      instance.failRestoreIds = {11};
      final container = makeContainer();
      await connect(container);
      final trashSub = container.listen(trashProvider, (_, _) {});
      final selSub = container.listen(trashMultiselectProvider, (_, _) {});
      addTearDown(trashSub.close);
      addTearDown(selSub.close);
      await container.read(trashProvider.future);

      final multi = container.read(trashMultiselectProvider.notifier);
      multi.start(10);
      multi.toggle(11);
      expect(container.read(trashMultiselectProvider).selectedIds, {10, 11});

      await multi.restoreSelected();

      expect(container.read(trashMultiselectProvider).selectedIds, {11});
      expect(container.read(trashMultiselectProvider).isBusy, isFalse);
    },
  );
}
