import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/presentation/metadata_controller.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

void main() {
  late FakeInstance instance;

  setUp(() {
    instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(
          5,
          'Invoice',
          documentCount: 2,
          libraryId: 1,
          color: '#a6cee3',
        ),
      ]
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp', documentCount: 1, libraryId: 1),
      ]
      ..documentTypes = const [
        FakeMetadataItem(1, 'Bill', documentCount: 1, libraryId: 1),
      ];
  });

  test('create, update and delete refresh the list and invalidate document metadata', () async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
    );
    addTearDown(container.dispose);

    await container.read(connectionControllerProvider.future);
    final metaSub = container.listen(documentMetadataProvider, (_, _) {});
    final listSub = container.listen(
      metadataItemsProvider(MetadataKind.tags),
      (_, _) {},
    );
    addTearDown(metaSub.close);
    addTearDown(listSub.close);

    final initialMeta = await container.read(documentMetadataProvider.future);
    expect(initialMeta.tags.map((t) => t.name), ['Invoice']);

    final initial = await container.read(
      metadataItemsProvider(MetadataKind.tags).future,
    );
    expect(initial.map((t) => t.name), ['Invoice']);

    final ctrl = container.read(
      metadataItemsProvider(MetadataKind.tags).notifier,
    );
    final created = await ctrl.create(
      name: 'Receipt',
      libraryId: 1,
      colorHex: '#00aa55',
    );
    expect(created.name, 'Receipt');

    final afterCreate = container
        .read(metadataItemsProvider(MetadataKind.tags))
        .value;
    expect(afterCreate?.map((t) => t.name), ['Invoice', 'Receipt']);

    final refreshedMeta = await container.read(documentMetadataProvider.future);
    expect(refreshedMeta.tags.map((t) => t.name), ['Invoice', 'Receipt']);

    await ctrl.updateItem(created.id, name: 'Receipts', colorHex: '#112233');
    final afterUpdate = container
        .read(metadataItemsProvider(MetadataKind.tags))
        .value;
    expect(afterUpdate?.map((t) => t.name), ['Invoice', 'Receipts']);

    await ctrl.deleteItem(created.id);
    final afterDelete = container
        .read(metadataItemsProvider(MetadataKind.tags))
        .value;
    expect(afterDelete?.map((t) => t.name), ['Invoice']);
  });
}
