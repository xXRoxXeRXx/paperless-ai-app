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
  testWidgets('files shared while the app runs open the upload form', (
    tester,
  ) async {
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf'), fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(find.text('Choose files'), findsOneWidget);
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Receipt.jpg'), findsOneWidget);
  });

  testWidgets('files shared to a closed app open the upload form when it '
      'starts', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      shareIntake: FakeShareIntake(
        initial: [fakeUploadFile('Letter.pdf'), fakeUploadFile('Scan.png')],
      ),
    );

    expect(find.text('Choose files'), findsOneWidget);
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Scan.png'), findsOneWidget);
    // Back leads home, as if the user had opened the form there.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets('files shared before the app is connected wait until it is', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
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

    expect(find.text('Choose files'), findsOneWidget);
    expect(find.text('Letter.pdf'), findsOneWidget);
  });

  testWidgets('a second share while the form is open adds to its files', (
    tester,
  ) async {
    final intake = FakeShareIntake(initial: [fakeUploadFile('Letter.pdf')]);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Receipt.jpg')]);
    await tester.pumpAndSettle();

    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Receipt.jpg'), findsOneWidget);
    // Still one form: back leads home.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets('only PDFs and images of a share reach the upload form', (
    tester,
  ) async {
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Letter.pdf'), fakeUploadFile('Notes.txt')]);
    await tester.pumpAndSettle();
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Notes.txt'), findsNothing);
  });

  testWidgets('a share with no PDF or image leaves the app where it is and '
      'says why', (tester) async {
    final intake = FakeShareIntake();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      shareIntake: intake,
    );

    intake.share([fakeUploadFile('Movie.mp4')]);
    await tester.pumpAndSettle();
    expect(find.text('Choose files'), findsNothing);
    expect(addDocumentFab, findsOneWidget);
    expect(
      find.text('Nothing to upload: only PDFs and images can be added.'),
      findsOneWidget,
    );
  });
}
