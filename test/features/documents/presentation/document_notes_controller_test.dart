import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_controller.dart';
import 'package:paperless_ai/features/documents/presentation/document_notes_controller.dart';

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

  Future<ProviderContainer> makeConnectedContainer() async {
    final container = testContainer(instance: instance, store: store);
    await container.read(connectionControllerProvider.future);
    return container;
  }

  setUp(() {
    instance = FakeInstance()
      ..version = '4.8.1'
      ..documents = const [FakeDocument(42)];
    store = FakeCredentialStore(credentials);
  });

  test('loads notes, adds a note and keeps documentDetailProvider noteCount in sync', () async {
    final container = await makeConnectedContainer();
    final detailSub = container.listen(documentDetailProvider(42), (_, _) {});
    final notesSub = container.listen(documentNotesProvider(42), (_, _) {});
    addTearDown(() {
      detailSub.close();
      notesSub.close();
    });

    expect(
      (await container.read(documentDetailProvider(42).future)).noteCount,
      0,
    );
    expect(await container.read(documentNotesProvider(42).future), isEmpty);

    await container
        .read(documentNotesProvider(42).notifier)
        .add('Paid on 2 April');

    final notes = container.read(documentNotesProvider(42)).value;
    expect(notes, hasLength(1));
    expect(notes!.single.text, 'Paid on 2 April');
    expect(
      (await container.read(documentDetailProvider(42).future)).noteCount,
      1,
    );
  });

  test(
    'deletes a note and keeps documentDetailProvider noteCount in sync',
    () async {
      instance.noteRecords[42] = [
        {
          'id': 7,
          'text': 'To be deleted',
          'createdAt': 1732800000000,
          'author': 'Alice',
          'canDelete': true,
        },
      ];
      final container = await makeConnectedContainer();
      final detailSub = container.listen(documentDetailProvider(42), (_, _) {});
      final notesSub = container.listen(documentNotesProvider(42), (_, _) {});
      addTearDown(() {
        detailSub.close();
        notesSub.close();
      });

      expect(
        (await container.read(documentDetailProvider(42).future)).noteCount,
        1,
      );
      expect(
        await container.read(documentNotesProvider(42).future),
        hasLength(1),
      );

      await container.read(documentNotesProvider(42).notifier).delete(7);

      expect(container.read(documentNotesProvider(42)).value, isEmpty);
      expect(
        (await container.read(documentDetailProvider(42).future)).noteCount,
        0,
      );
    },
  );
}
