import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_intake.dart';
import '../../support/sign_in.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

void main() {
  testWidgets('files shared while the app runs start uploading directly and '
      'show a snackbar with a View action', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf'), fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(find.text('Uploading 2 files…'), findsOneWidget);
    expect(instance.uploads.map((u) => u.fileName), [
      'Letter.pdf',
      'Receipt.jpg',
    ]);
    // Stays on Overview until the user taps View.
    expect(addDocumentFab, findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Receipt.jpg'), findsOneWidget);
  });

  testWidgets(
    'files shared to a closed app upload immediately when it starts',
    (tester) async {
      final instance = FakeInstance();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
        shareIntake: FakeShareIntake(
          initial: [fakeUploadFile('Letter.pdf'), fakeUploadFile('Scan.png')],
        ),
      );

      expect(instance.uploads.map((u) => u.fileName), [
        'Letter.pdf',
        'Scan.png',
      ]);
      expect(addDocumentFab, findsOneWidget);
    },
  );

  testWidgets('files shared before the app is connected wait until it is', (
    tester,
  ) async {
    final instance = FakeInstance();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
    );
    expect(find.text('Connect to an Instance'), findsOneWidget);

    await signInFromStart(tester);

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('files shared after signing out upload once signed in again', (
    tester,
  ) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );
    await signOutFromAccounts(tester);

    intake.share([fakeUploadFile('Letter.pdf')]);
    await tester.pumpAndSettle();
    expect(instance.uploads, isEmpty);
    await signInFromStart(tester);

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('a share without the upload Capability uploads nothing and '
      'says why', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      scopes: {'read', 'write', 'delete', 'metadata', 'chat'},
    );
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf')]);
    await tester.pumpAndSettle();

    expect(instance.uploads, isEmpty);
    expect(find.text('Uploading 1 file…'), findsNothing);
    expect(
      find.text(
        'The shared files were not uploaded. Your API Key lacks the upload '
        'permission.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('files shared while Capabilities are detected wait, then '
      'upload once upload is allowed', (tester) async {
    final detection = Completer<void>();
    final instance = FakeInstance()
      ..holdRequest = (request) =>
          request.method == 'GET' && request.uri.path == '/api/libraries'
          ? detection.future
          : null;
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]),
      settle: false,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(instance.uploads, isEmpty);

    detection.complete();
    await tester.pumpAndSettle();

    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('a second share appends to the upload queue', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(instance.uploads.map((u) => u.fileName), [
      'Letter.pdf',
      'Receipt.jpg',
    ]);
  });

  testWidgets('only PDFs and images of a share are uploaded', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf'), fakeUploadFile('Notes.txt')]);
    await tester.pumpAndSettle();
    expect(instance.uploads.map((u) => u.fileName), ['Letter.pdf']);
  });

  testWidgets('a share with no PDF or image leaves the app where it is and '
      'says why', (tester) async {
    final instance = FakeInstance();
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Movie.mp4')]);
    await tester.pumpAndSettle();
    expect(instance.uploads, isEmpty);
    expect(addDocumentFab, findsOneWidget);
    expect(
      find.text('Nothing to upload: only PDFs and images can be added.'),
      findsOneWidget,
    );
  });
}
