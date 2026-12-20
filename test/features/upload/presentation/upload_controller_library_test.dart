import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_preference_store.dart';
import '../../../support/fake_upload_staging_store.dart';
import '../../../support/test_container.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(FutureOr<bool> Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!await done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

const _company = UploadLibrary(id: 2, name: 'Company');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final credentials = Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  );

  late FakeInstance instance;
  late FakePreferenceStore preferences;
  late FakeUploadStagingStore staging;

  setUp(() {
    instance = FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
        FakeLibrary(id: 2, name: 'Company', role: 'editor'),
      ];
    preferences = FakePreferenceStore();
    staging = FakeUploadStagingStore();
  });

  Future<ProviderContainer> connected() async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(credentials),
      preferences: preferences,
      uploadStaging: staging,
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    return container;
  }

  /// Uploads [name] and waits until the Instance answered.
  Future<UploadItem> upload(ProviderContainer container, String name) async {
    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf(name),
    ]);
    UploadItem? item() => container
        .read(uploadControllerProvider)
        .items
        .where((i) => i.fileName == name)
        .firstOrNull;
    await _eventually(() => item() != null && !item()!.stage.isUnsent);
    return item()!;
  }

  test('without a chosen Library no libraryId is sent', () async {
    final container = await connected();

    final item = await upload(container, 'Default.pdf');

    expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
    expect(item.library, isNull);
    expect(item.sentToDefaultLibrary, isFalse);
  });

  test('the chosen Library is sent and kept on the queue entry, also '
      'across a restart', () async {
    final container = await connected();
    await container.read(uploadLibraryProvider.notifier).select(_company);

    final item = await upload(container, 'Invoice.pdf');

    expect(instance.uploads.single.fields['libraryId'], ['2']);
    expect(instance.documents.last.libraryId, 2);
    expect(item.library, _company);
    expect(item.sentToDefaultLibrary, isFalse);
    await _eventually(
      () async =>
          (await UploadQueueStore(preferences).read()).singleOrNull?.library !=
          null,
    );
    final persisted = (await UploadQueueStore(preferences).read()).single;
    expect(persisted.library, _company);

    final restarted = await connected();
    restarted.read(uploadControllerProvider);
    await _eventually(
      () => restarted.read(uploadControllerProvider).items.isNotEmpty,
    );
    expect(
      restarted.read(uploadControllerProvider).items.single.library,
      _company,
    );
  });

  test('a chosen Library missing from the Capabilities is not sent, and the '
      'entry is marked', () async {
    final container = await connected();
    await container
        .read(uploadLibraryProvider.notifier)
        .select(const UploadLibrary(id: 9, name: 'Old'));

    final item = await upload(container, 'Letter.pdf');

    expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
    expect(item.stage, isNot(UploadStage.failed));
    expect(item.library?.name, 'Old');
    expect(item.sentToDefaultLibrary, isTrue);
  });

  test('a Library the Instance refuses despite the Capabilities is retried '
      'once without it, and the entry is marked', () async {
    final container = await connected();
    await container.read(uploadLibraryProvider.notifier).select(_company);
    // Write access lost after the Capabilities were read.
    instance.libraries = const [
      FakeLibrary(id: 1, name: 'Home', role: 'editor'),
      FakeLibrary(id: 2, name: 'Company', role: 'viewer'),
    ];

    final item = await upload(container, 'Contract.pdf');

    expect(instance.uploads.map((u) => u.fields['libraryId']), [
      ['2'],
      null,
    ]);
    expect(instance.uploads.map((u) => u.idempotencyKey).toSet(), hasLength(1));
    expect(item.reachedInstance, isTrue);
    expect(item.sentToDefaultLibrary, isTrue);
  });

  test(
    'a deleted Library the Instance rejects is retried once without it',
    () async {
      final container = await connected();
      await container.read(uploadLibraryProvider.notifier).select(_company);
      instance.libraries = const [
        FakeLibrary(id: 1, name: 'Home', role: 'editor'),
      ];

      final item = await upload(container, 'Receipt.pdf');

      expect(instance.uploads, hasLength(2));
      expect(item.reachedInstance, isTrue);
      expect(item.sentToDefaultLibrary, isTrue);
    },
  );

  test('an upload keeps the Library it was queued with when the setting '
      'changes', () async {
    final container = await connected();
    await container.read(uploadLibraryProvider.notifier).select(_company);
    final gate = instance.uploadGate = Completer<void>();
    final controller = container.read(uploadControllerProvider.notifier);

    await controller.enqueue([_pdf('First.pdf')]);
    await container.read(uploadLibraryProvider.notifier).select(null);
    gate.complete();
    await _eventually(
      () => container
          .read(uploadControllerProvider)
          .items
          .every((i) => !i.stage.isUnsent),
    );

    expect(instance.uploads.single.fields['libraryId'], ['2']);
  });
}
