import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance] and opens the upload form from home.
Future<void> _openUpload(
  WidgetTester tester,
  FakeInstance instance, {
  FakeDocumentPicker? picker,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    picker: picker,
  );
  final entry = find.text(locale.languageCode == 'de' ? 'Hochladen' : 'Upload');
  await tester.scrollUntilVisible(entry, 100);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

Future<void> _chooseFiles(WidgetTester tester) async {
  await tester.tap(find.text('Choose files'));
  await tester.pumpAndSettle();
}

Future<void> _upload(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('upload-start')));
  await tester.pumpAndSettle();
}

/// Scrolls the form until [target] shows, then taps it.
Future<void> _tapInForm(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Lets one polling round of the Processing Status happen.
Future<void> _nextPoll(WidgetTester tester) async {
  await tester.pump(UploadController.pollInterval);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('picked files are uploaded and followed until processed, then '
      'the Document can be opened', (tester) async {
    final instance = FakeInstance();
    final picker = FakeDocumentPicker([
      fakeUploadFile('Letter.pdf'),
      fakeUploadFile('Receipt.jpg'),
    ]);
    await _openUpload(tester, instance, picker: picker);

    await _chooseFiles(tester);
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Receipt.jpg'), findsOneWidget);

    await _upload(tester);
    expect(instance.uploads.map((u) => u.fileName), [
      'Letter.pdf',
      'Receipt.jpg',
    ]);
    expect(find.text('Stored. Processing…'), findsNWidgets(2));

    final letter = instance.documents.firstWhere(
      (d) => d.originalFileName == 'Letter.pdf',
    );
    instance.setStatus(letter.id, 'processed');
    await _nextPoll(tester);

    expect(find.text('Ready.'), findsOneWidget);
    expect(find.text('Stored. Processing…'), findsOneWidget);
    await tester.tap(find.text('Open document'));
    await tester.pumpAndSettle();
    expect(find.text('Letter'), findsWidgets);
  });
}
