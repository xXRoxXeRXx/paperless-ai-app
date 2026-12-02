import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_intake.dart';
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

    await tester.tap(find.text('Connect to an Instance'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Instance URL'),
      FakeInstance.baseUrl,
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Username'),
      FakeInstance.validUsername,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password'),
      FakeInstance.validPassword,
    );
    final signInButton = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(signInButton);
    await tester.pumpAndSettle();
    await tester.tap(signInButton);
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
