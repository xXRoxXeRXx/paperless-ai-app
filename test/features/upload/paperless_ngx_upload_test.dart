import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_ngx_instance.dart';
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

    test('an accepted file is handed on and its staged copy deleted', () async {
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
        await _eventually(() => stageOf(container) == UploadStage.forwarded);

        expect(stageOf(container), UploadStage.forwarded);
        expect(ngx.uploads.single.fileName, 'Bill.pdf');
      },
    );

    test('a file type Paperless-ngx refuses is rejected', () async {
      final container = await connected();

      await container.read(uploadControllerProvider.notifier).enqueue([
        UploadFile.fromBytes(Uint8List.fromList([1, 2, 3]), name: 'tool.exe'),
      ]);
      await _eventually(() => stageOf(container) == UploadStage.rejected);

      expect(stageOf(container), UploadStage.rejected);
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
      final ngx = FakeNgxInstance()
        ..users[0] = _userWith({'documents.view_document'});
      await start(tester, ngx);

      expect(overviewScreen, findsOneWidget);
      expect(addDocumentFab, findsNothing);
    });
  });
}
