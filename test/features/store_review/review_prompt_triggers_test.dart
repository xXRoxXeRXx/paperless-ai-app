import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/app_info/app_version.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/store_review/store_review.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';
import 'package:paperless_ai/features/store_review/data/review_prompt.dart';
import 'package:paperless_ai/features/store_review/presentation/review_prompt_triggers.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_store_review.dart';
import '../../support/test_container.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePreferenceStore preferences;
  late FakeStoreReview store;
  late FakeInstance instance;

  /// One upload short of a review request.
  setUp(() {
    preferences = FakePreferenceStore()
      ..values[ReviewPrompt.uploadsKey] = ReviewPrompt.minUploads - 1
      ..values[ReviewPrompt.activeDaysKey] = ReviewPrompt.minActiveDays;
    store = FakeStoreReview(storeInstall: true);
    instance = FakeInstance();
  });

  Object? uploads() => preferences.values[ReviewPrompt.uploadsKey];

  Future<ProviderContainer> startApp() async {
    final container = testContainer(
      instance: instance,
      store: FakeCredentialStore(fakeInstanceCredentials),
      preferences: preferences,
      overrides: [
        storeReviewProvider.overrideWithValue(store),
        appVersionProvider.overrideWithValue(const AsyncData('1.0.0 (1)')),
      ],
    );
    container.read(reviewPromptTriggersProvider);
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    return container;
  }

  /// Waits until every queued file has an outcome, and what follows it.
  Future<List<UploadItem>> settle(ProviderContainer container) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    List<UploadItem> items() => container.read(uploadControllerProvider).items;
    while ((items().isEmpty || items().any((i) => i.stage.isUnsent)) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return items();
  }

  test('asks after a file the user chose was accepted', () async {
    final container = await startApp();
    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf('One.pdf'),
    ]);
    expect((await settle(container)).single.reachedInstance, isTrue);
    expect(uploads(), ReviewPrompt.minUploads);
    expect(store.requests, 1);
  });

  test('does not count a file from a Watched Folder', () async {
    final container = await startApp();
    await container
        .read(uploadControllerProvider.notifier)
        .enqueueFromWatchedFolders([
          (
            _pdf('Auto.pdf'),
            const UploadOrigin(
              folderId: 'f',
              folderName: 'Scans',
              sha256: 'abc',
            ),
          ),
        ], accountId: container.read(activeAccountIdProvider));
    expect((await settle(container)).single.reachedInstance, isTrue);
    expect(uploads(), ReviewPrompt.minUploads - 1);
    expect(store.requests, 0);
  });

  test('a failed upload stops requests, also once it is sent again', () async {
    instance.loseNextUploadAnswer = true;
    final container = await startApp();
    final controller = container.read(uploadControllerProvider.notifier);
    await controller.enqueue([_pdf('Lost.pdf')]);
    final failed = (await settle(container)).single;
    expect(failed.stage, UploadStage.failed);

    await controller.retry(failed.id);
    expect((await settle(container)).single.reachedInstance, isTrue);
    expect(uploads(), ReviewPrompt.minUploads);
    expect(store.requests, 0);
  });

  test(
    'a failure and uploads kept from the last start count for nothing',
    () async {
      instance.loseNextUploadAnswer = true;
      final before = await startApp();
      final controller = before.read(uploadControllerProvider.notifier);
      await controller.enqueue([_pdf('Lost.pdf')]);
      await settle(before);
      await controller.enqueue([_pdf('Stored.pdf')]);
      await settle(before);
      before.dispose();
      preferences.values[ReviewPrompt.uploadsKey] = ReviewPrompt.minUploads - 1;

      final container = await startApp();
      expect(await settle(container), hasLength(2));
      expect(uploads(), ReviewPrompt.minUploads - 1);
      await container.read(uploadControllerProvider.notifier).enqueue([
        _pdf('New.pdf'),
      ]);
      await settle(container);
      expect(store.requests, 1);
    },
  );

  test('a failed sign-in stops requests', () async {
    final container = await startApp();
    final flow = container.listen(connectFlowControllerProvider, (_, _) {});
    final connect = container.read(connectFlowControllerProvider.notifier);
    await connect.submitUrl(FakeInstance.baseUrl);
    await connect.submitApiToken('wrong');
    expect(flow.read().requestError, isNotNull);

    await container.read(uploadControllerProvider.notifier).enqueue([
      _pdf('One.pdf'),
    ]);
    expect((await settle(container)).single.reachedInstance, isTrue);
    expect(store.requests, 0);
  });
}
