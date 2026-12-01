import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../../support/fake_app_log_store.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_document_picker.dart';
import '../../../support/fake_instance.dart';
import '../../../support/test_container.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeInstance instance;

  Future<ProviderContainer> connected() async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );
    await container.read(connectionControllerProvider.future);
    container.listen(uploadControllerProvider, (_, _) {});
    return container;
  }

  setUp(() {
    instance = FakeInstance();
  });

  test('updates title, created date, correspondent, and document type on '
      'draft metadata', () async {
    final container = await connected();
    final controller = container.read(uploadControllerProvider.notifier);
    final date = DateTime(2026, 4, 15);

    controller
      ..setTitle('Electricity bill')
      ..setCreated(date)
      ..setCorrespondent(3)
      ..setDocumentType(2);

    var metadata = container.read(uploadControllerProvider).metadata;
    expect(metadata.title, 'Electricity bill');
    expect(metadata.created, date);
    expect(metadata.correspondentId, 3);
    expect(metadata.documentTypeId, 2);

    controller
      ..setCreated(null)
      ..setCorrespondent(null)
      ..setDocumentType(null);

    metadata = container.read(uploadControllerProvider).metadata;
    expect(metadata.title, 'Electricity bill');
    expect(metadata.created, isNull);
    expect(metadata.correspondentId, isNull);
    expect(metadata.documentTypeId, isNull);
  });

  test('toggles tags without duplicates', () async {
    final container = await connected();
    final controller = container.read(uploadControllerProvider.notifier);

    controller
      ..toggleTag(5)
      ..toggleTag(7);
    expect(container.read(uploadControllerProvider).metadata.tagIds, [5, 7]);

    controller.toggleTag(5);
    expect(container.read(uploadControllerProvider).metadata.tagIds, [7]);

    controller.toggleTag(5);
    expect(container.read(uploadControllerProvider).metadata.tagIds, [7, 5]);
  });

  test('switching Library clears Library-scoped metadata while keeping title '
      'and created date', () async {
    final container = await connected();
    final controller = container.read(uploadControllerProvider.notifier);
    final date = DateTime(2026, 4, 15);

    controller
      ..selectLibrary(1)
      ..setTitle('Tax return')
      ..setCreated(date)
      ..toggleTag(5)
      ..setCorrespondent(3)
      ..setDocumentType(2);

    // Selecting the same Library is a no-op.
    controller.selectLibrary(1);
    var metadata = container.read(uploadControllerProvider).metadata;
    expect(metadata.libraryId, 1);
    expect(metadata.tagIds, [5]);
    expect(metadata.correspondentId, 3);
    expect(metadata.documentTypeId, 2);

    // Switching to another Library clears tags, correspondent, and document type.
    controller.selectLibrary(4);
    metadata = container.read(uploadControllerProvider).metadata;
    expect(metadata.libraryId, 4);
    expect(metadata.title, 'Tax return');
    expect(metadata.created, date);
    expect(metadata.tagIds, isEmpty);
    expect(metadata.correspondentId, isNull);
    expect(metadata.documentTypeId, isNull);
  });

  test('addFiles preserves draft metadata and uploadAll sends it then clears '
      'both draft and metadata', () async {
    final container = await connected();
    final controller = container.read(uploadControllerProvider.notifier);

    controller
      ..addFiles([fakeUploadFile('A.pdf')])
      ..setTitle('Receipt')
      ..selectLibrary(4)
      ..toggleTag(5)
      ..setCorrespondent(3)
      ..addFiles([fakeUploadFile('B.pdf')]);

    final beforeUpload = container.read(uploadControllerProvider);
    expect(beforeUpload.draft.map((f) => f.name), ['A.pdf', 'B.pdf']);
    expect(beforeUpload.metadata.title, 'Receipt');
    expect(beforeUpload.metadata.libraryId, 4);
    expect(beforeUpload.metadata.tagIds, [5]);
    expect(beforeUpload.metadata.correspondentId, 3);

    await controller.uploadAll();

    expect(instance.uploads, hasLength(2));
    for (final upload in instance.uploads) {
      expect(upload.fields, {
        'title': ['Receipt'],
        'tags': ['Invoice'],
        'correspondent': ['ACME Corp'],
        'libraryId': ['4'],
      });
    }

    final afterUpload = container.read(uploadControllerProvider);
    expect(afterUpload.draft, isEmpty);
    expect(afterUpload.metadata.title, isNull);
    expect(afterUpload.metadata.created, isNull);
    expect(afterUpload.metadata.libraryId, isNull);
    expect(afterUpload.metadata.tagIds, isEmpty);
    expect(afterUpload.metadata.correspondentId, isNull);
    expect(afterUpload.metadata.documentTypeId, isNull);
    expect(afterUpload.items, hasLength(2));
  });

  test(
    'catches and logs PendingUploadStore write failures without throwing',
    () async {
      final logStore = FakeAppLogStore();
      final container = testContainer(
        instance: instance,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
          ),
        ),
        logs: logStore,
        overrides: [
          pendingUploadStoreProvider.overrideWithValue(
            _FailingWritePendingUploadStore(),
          ),
        ],
      );
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      container.listen(uploadControllerProvider, (_, _) {});

      final controller = container.read(uploadControllerProvider.notifier);
      controller.addFiles([fakeUploadFile('A.pdf')]);
      await controller.uploadAll();
      // Let the unawaited _keepPending and logger complete.
      await Future<void>.delayed(Duration.zero);

      final entries = await logStore.readAll();
      expect(
        entries.any(
          (e) =>
              e.level == AppLogLevel.warning &&
              e.tag == 'upload' &&
              e.detail!.contains('disk full'),
        ),
        isTrue,
      );
    },
  );
}

class _FailingWritePendingUploadStore implements PendingUploadStore {
  @override
  Future<List<PendingUpload>> read() async => const [];

  @override
  Future<void> write(List<PendingUpload> pending) async {
    throw Exception('disk full');
  }
}
