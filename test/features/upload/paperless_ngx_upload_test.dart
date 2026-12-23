import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/presentation/poll_schedule.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_poll_schedule.dart';
import '../../support/fake_upload_staging_store.dart';
import '../../support/test_app.dart';
import '../../support/test_container.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

FakeNgxUser _userWith(Set<String> permissions) => FakeNgxUser(
  id: 3,
  username: FakeNgxInstance.validUsername,
  password: FakeNgxInstance.validPassword,
  token: FakeNgxInstance.validToken,
  permissions: permissions,
);

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('upload queue', () {
    late FakeNgxInstance ngx;
    late FakeUploadStagingStore staging;

    Future<ProviderContainer> connected() async {
      final container = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore(_credentials),
        uploadStaging: staging,
      );
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      return container;
    }

    UploadStage stageOf(ProviderContainer c) =>
        c.read(uploadControllerProvider).items.single.stage;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      ngx = FakeNgxInstance();
      staging = FakeUploadStagingStore();
    });

    test('without the permission to view tasks, an accepted file is handed '
        'on and its staged copy deleted', () async {
      ngx.users[0] = _userWith({'view_document', 'add_document'});
      final container = await connected();

      await container.read(uploadControllerProvider.notifier).enqueue([
        _pdf('Bill.pdf'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.forwarded);

      expect(stageOf(container), UploadStage.forwarded);
      expect(ngx.uploads.single.fileName, 'Bill.pdf');
      await _eventually(() => staging.files.isEmpty);
      expect(staging.files, isEmpty);
    });

    test(
      'a server error fails the upload, and retrying sends it again',
      () async {
        final container = await connected();
        ngx.failRequest = (r) =>
            r.uri.path == '/api/documents/post_document/' ? 500 : null;

        final controller = container.read(uploadControllerProvider.notifier);
        await controller.enqueue([_pdf('Bill.pdf')]);
        await _eventually(() => stageOf(container) == UploadStage.failed);
        expect(stageOf(container), UploadStage.failed);
        expect(ngx.uploads, isEmpty);
        expect(staging.files, hasLength(1), reason: 'kept for the retry');

        ngx.failRequest = null;
        final item = container.read(uploadControllerProvider).items.single;
        expect(item.canRetry, isTrue);
        await controller.retry(item.id);
        await _eventually(() => stageOf(container) == UploadStage.processing);

        expect(stageOf(container), UploadStage.processing);
        expect(ngx.uploads.single.fileName, 'Bill.pdf');
      },
    );

    for (final (release, versions) in [
      ('2.20.0', {9}),
      ('3.0.0', {9, 10}),
    ]) {
      test('on $release, retrying an upload whose answer was lost does not '
          'store it twice', () async {
        ngx
          ..version = release
          ..apiVersions = versions;
        final container = await connected();
        ngx.loseNextUploadAnswer = true;

        final controller = container.read(uploadControllerProvider.notifier);
        await controller.enqueue([_pdf('Bill.pdf')]);
        await _eventually(() => stageOf(container) == UploadStage.failed);
        expect(stageOf(container), UploadStage.failed);
        final document = ngx.consumeTask(ngx.uploads.single.taskId)!;

        final item = container.read(uploadControllerProvider).items.single;
        await controller.retry(item.id);
        await controller.checkStatusNow();
        await _eventually(() => stageOf(container) == UploadStage.stored);

        expect(stageOf(container), UploadStage.stored);
        expect(
          container
              .read(uploadControllerProvider)
              .items
              .single
              .openableDocumentId,
          document.id,
        );
        expect(ngx.uploads, hasLength(1), reason: 'not posted again');
        expect(ngx.documents, hasLength(1));
      });
    }

    for (final status in [502, 503, 504]) {
      test('retrying an upload the Instance took but a proxy answered with '
          '$status does not store it twice', () async {
        ngx
          ..version = '3.0.0'
          ..apiVersions = {9, 10}
          ..nextUploadGatewayError = status;
        final container = await connected();

        final controller = container.read(uploadControllerProvider.notifier);
        await controller.enqueue([_pdf('Bill.pdf')]);
        await _eventually(() => stageOf(container) == UploadStage.failed);
        expect(stageOf(container), UploadStage.failed);
        final document = ngx.consumeTask(ngx.uploads.single.taskId)!;

        await controller.retry(
          container.read(uploadControllerProvider).items.single.id,
        );
        await controller.checkStatusNow();
        await _eventually(() => stageOf(container) == UploadStage.duplicate);

        final item = container.read(uploadControllerProvider).items.single;
        expect(item.stage, UploadStage.duplicate);
        expect(item.openableDocumentId, document.id);
        expect(ngx.uploads, hasLength(1), reason: 'not posted again');
        expect(ngx.documents, hasLength(1));
      });
    }

    test('a file the Instance held before a gateway error is a duplicate, '
        'not newly stored', () async {
      ngx
        ..version = '3.0.0'
        ..apiVersions = {9, 10};
      final container = await connected();
      final controller = container.read(uploadControllerProvider.notifier);
      await controller.enqueue([_pdf('Bill.pdf')]);
      await _eventually(() => stageOf(container) == UploadStage.processing);
      final older = ngx.consumeTask(ngx.uploads.single.taskId)!;

      ngx.failRequest = (r) =>
          r.uri.path == '/api/documents/post_document/' ? 503 : null;
      await controller.enqueue([_pdf('Bill.pdf')]);
      UploadItem second() => container
          .read(uploadControllerProvider)
          .items
          .firstWhere(
            (i) => i.phase is! ProcessingPhase && i.phase is! StoredPhase,
          );
      await _eventually(
        () => container
            .read(uploadControllerProvider)
            .items
            .any((i) => i.stage == UploadStage.failed),
      );
      ngx.failRequest = null;
      await controller.retry(second().id);
      await _eventually(() => second().stage == UploadStage.duplicate);

      expect(second().stage, UploadStage.duplicate);
      expect(second().openableDocumentId, older.id);
      expect(ngx.uploads, hasLength(1));
    });

    test('a gateway error in the background fails the upload instead of '
        'sending it again on return', () async {
      final schedule = FakePollSchedule();
      final container = testContainer(
        httpAdapter: ngx,
        store: FakeCredentialStore(_credentials),
        uploadStaging: staging,
        overrides: [pollScheduleProvider.overrideWithValue(schedule.create)],
      );
      await container.read(connectionControllerProvider.future);
      await container.read(capabilitiesProvider.future);
      ngx.failRequest = (r) {
        if (r.uri.path != '/api/documents/post_document/') return null;
        schedule.hide();
        return 503;
      };

      await container.read(uploadControllerProvider.notifier).enqueue([
        _pdf('Bill.pdf'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.failed);

      final phase = container.read(uploadControllerProvider).items.single.phase;
      expect(phase, isA<SendFailedPhase>());
      expect((phase as SendFailedPhase).afterServerError, isTrue);
    });

    group('Processing status', () {
      Future<(ProviderContainer, String)> uploaded() async {
        final container = await connected();
        await container.read(uploadControllerProvider.notifier).enqueue([
          _pdf('Bill.pdf'),
        ]);
        await _eventually(() => stageOf(container) == UploadStage.processing);
        expect(stageOf(container), UploadStage.processing);
        return (container, ngx.uploads.single.taskId);
      }

      Future<void> check(ProviderContainer container) =>
          container.read(uploadControllerProvider.notifier).checkStatusNow();

      UploadItem itemOf(ProviderContainer c) =>
          c.read(uploadControllerProvider).items.single;

      test('follows the task until it succeeds, on 2.x', () async {
        final (container, taskId) = await uploaded();

        await check(container);
        expect(stageOf(container), UploadStage.processing);

        ngx.tasks[taskId] = {...ngx.tasks[taskId]!, 'status': 'STARTED'};
        await check(container);
        expect(stageOf(container), UploadStage.processing);

        ngx.finishTask(taskId, relatedDocument: '42');
        await check(container);
        expect(stageOf(container), UploadStage.processed);
        expect(itemOf(container).openableDocumentId, 42);

        final polls = ngx.requests.where((r) => r.uri.path == '/api/tasks/');
        expect(polls.first.uri.queryParameters, {'task_id': taskId});
        expect(
          ngx.requests.where((r) => r.uri.path.contains('acknowledge')),
          isEmpty,
        );
      });

      test('reads the Document id as a number on 3.x', () async {
        final (container, taskId) = await uploaded();

        ngx.finishTask(taskId, relatedDocument: 43);
        await check(container);
        expect(itemOf(container).openableDocumentId, 43);
      });

      test('a duplicate is skipped', () async {
        final (container, taskId) = await uploaded();

        ngx.finishTask(
          taskId,
          status: 'FAILURE',
          result:
              'Bill.pdf: Not consuming Bill.pdf: It is a duplicate of '
              'Bill (#7)',
        );
        await check(container);
        expect(stageOf(container), UploadStage.processingSkipped);
        expect(itemOf(container).openableDocumentId, 7);
      });

      test('a duplicate is skipped on API v10 and opens the Document it '
          'duplicates', () async {
        ngx.apiVersions = {9, 10};
        final (container, taskId) = await uploaded();

        ngx.finishTaskAsDuplicate(taskId, 8);
        await check(container);
        expect(stageOf(container), UploadStage.processingSkipped);
        expect(itemOf(container).openableDocumentId, 8);
      });

      test('a failure fails processing', () async {
        final (container, taskId) = await uploaded();

        ngx.finishTask(taskId, status: 'FAILURE', result: 'OCR failed');
        await check(container);
        expect(stageOf(container), UploadStage.processingFailed);
        expect(itemOf(container).openableDocumentId, isNull);
      });

      test('a revoked task fails processing', () async {
        final (container, taskId) = await uploaded();

        ngx.finishTask(taskId, status: 'REVOKED');
        await check(container);
        expect(stageOf(container), UploadStage.processingFailed);
      });

      test('the status is unknown after three failed checks', () async {
        final (container, _) = await uploaded();
        ngx.failRequest = (r) => r.uri.path == '/api/tasks/' ? 500 : null;

        for (var i = 0; i < 3; i++) {
          await check(container);
        }
        expect(stageOf(container), UploadStage.statusUnknown);
      });
    });

    test('a file type Paperless-ngx refuses is rejected', () async {
      final container = await connected();

      await container.read(uploadControllerProvider.notifier).enqueue([
        UploadFile.fromBytes(Uint8List.fromList([1, 2, 3]), name: 'tool.exe'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.rejected);

      expect(stageOf(container), UploadStage.rejected);
      expect(ngx.uploads, isEmpty);
    });

    const docx =
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

    test('an Office file is sent with its MIME type and stored when the '
        'Instance has Tika', () async {
      ngx.supportedUploadTypes.add(docx);
      final container = await connected();

      await container.read(uploadControllerProvider.notifier).enqueue([
        UploadFile.fromBytes(Uint8List.fromList([1, 2, 3]), name: 'Bill.docx'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.processing);

      expect(stageOf(container), UploadStage.processing);
      expect(ngx.uploads.single.fileName, 'Bill.docx');
      expect(ngx.uploads.single.contentType, docx);
    });

    test('an Office file the Instance refuses without Tika shows its reason '
        'and is not retried', () async {
      final container = await connected();

      await container.read(uploadControllerProvider.notifier).enqueue([
        UploadFile.fromBytes(Uint8List.fromList([1, 2, 3]), name: 'Bill.docx'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.rejected);

      final item = container.read(uploadControllerProvider).items.single;
      expect(item.stage, UploadStage.rejected);
      expect(
        (item.phase as RejectedPhase).reason,
        'document: Unsupported mime type $docx',
      );
      expect(item.canRetry, isFalse);
      await container.read(uploadControllerProvider.notifier).retryAllFailed();
      expect(ngx.uploads, isEmpty);
    });
  });

  group('entry points', () {
    Future<void> start(
      WidgetTester tester,
      FakeNgxInstance ngx, {
      FakeDocumentPicker? picker,
    }) => pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      picker: picker,
      store: FakeCredentialStore(_credentials),
    );

    testWidgets('a picked file is uploaded to Paperless-ngx', (tester) async {
      final ngx = FakeNgxInstance();
      final picker = FakeDocumentPicker([fakeUploadFile('Bill.pdf')]);
      await start(tester, ngx, picker: picker);

      expect(addDocumentFab, findsOneWidget);
      await openFromAddDocumentFab(tester, 'Upload file');

      expect(ngx.uploads.single.fileName, 'Bill.pdf');
    });

    testWidgets('without the add permission there is no way to add '
        'Documents', (tester) async {
      final ngx = FakeNgxInstance()..users[0] = _userWith({'view_document'});
      await start(tester, ngx);

      expect(overviewScreen, findsOneWidget);
      expect(addDocumentFab, findsNothing);
    });
  });
}
