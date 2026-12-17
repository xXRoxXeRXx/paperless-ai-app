import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_upload_staging_store.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openUploadsScreen(
  WidgetTester tester, {
  FakeInstance? instance,
  FakeDocumentPicker? picker,
  FakePreferenceStore? preferences,
  FakeUploadStagingStore? staging,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    picker: picker,
    preferences: preferences,
    uploadStaging: staging,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Uploads'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows empty state with Upload file, Scan document and FAB', (
    tester,
  ) async {
    await _openUploadsScreen(tester, instance: FakeInstance());

    expect(find.text('No uploads yet'), findsOneWidget);
    expect(find.text('Upload file'), findsOneWidget);
    expect(find.text('Scan document'), findsOneWidget);
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets('picking files from empty state uploads them and splits active '
      'and completed sections', (tester) async {
    final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
    final picker = FakeDocumentPicker([fakeUploadFile('Invoice.pdf')]);
    await _openUploadsScreen(tester, instance: instance, picker: picker);

    await tester.tap(find.text('Upload file'));
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Invoice.pdf'), findsOneWidget);
    expect(find.text('Clear completed'), findsOneWidget);
    expect(addDocumentFab, findsOneWidget);

    await tester.tap(find.text('Clear completed'));
    await tester.pumpAndSettle();
    expect(find.text('No uploads yet'), findsOneWidget);
  });

  testWidgets('shows Retry all when multiple uploads fail and lets the user '
      'retry or remove items', (tester) async {
    final instance = FakeInstance()
      ..uploadOutcome = (_) => FakeUploadOutcome.failed;
    final picker = FakeDocumentPicker([
      fakeUploadFile('One.pdf'),
      fakeUploadFile('Two.pdf'),
    ]);
    await _openUploadsScreen(tester, instance: instance, picker: picker);

    await tester.tap(find.text('Upload file'));
    await tester.pumpAndSettle();

    expect(find.text('Active & failed'), findsOneWidget);
    expect(find.text('Retry all'), findsOneWidget);
    expect(find.byTooltip('Try again'), findsNWidgets(2));
    expect(find.byTooltip('Remove'), findsNWidgets(2));

    // Remove the first failed item.
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();
    expect(find.text('Retry all'), findsNothing);
    expect(find.byTooltip('Try again'), findsOneWidget);

    // Retry the remaining item successfully.
    instance.uploadOutcome = (_) => FakeUploadOutcome.stored;
    instance.archiveMode = FakeArchiveMode.paperless;
    await tester.tap(find.byTooltip('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Active & failed'), findsNothing);
  });

  testWidgets('an Office file the Instance refuses shows its reason and '
      'offers no retry', (tester) async {
    final instance = FakeInstance()
      ..uploadOutcome = (_) => FakeUploadOutcome.rejected;
    final picker = FakeDocumentPicker([fakeUploadFile('Invoice.docx')]);
    await _openUploadsScreen(tester, instance: instance, picker: picker);

    await tester.tap(find.text('Upload file'));
    await tester.pumpAndSettle();

    expect(
      instance.uploads.single.contentType,
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
    expect(find.text('Invoice.docx'), findsOneWidget);
    expect(
      find.text('Rejected by the Instance: Unsupported file type'),
      findsOneWidget,
    );
    expect(find.byTooltip('Try again'), findsNothing);
    expect(instance.uploads, hasLength(1));
  });

  testWidgets('cancelling a waiting upload removes it from the queue', (
    tester,
  ) async {
    final gate = Completer<void>();
    final instance = FakeInstance()..uploadGate = gate;
    final picker = FakeDocumentPicker([
      fakeUploadFile('First.pdf'),
      fakeUploadFile('Second.pdf'),
    ]);
    await _openUploadsScreen(tester, instance: instance, picker: picker);

    await tester.tap(find.text('Upload file'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('First.pdf'), findsOneWidget);
    expect(find.text('Second.pdf'), findsOneWidget);
    expect(find.byTooltip('Cancel upload'), findsNWidgets(2));

    // Cancel the waiting upload.
    await tester.tap(find.byTooltip('Cancel upload').last);
    await tester.pump();
    expect(find.text('Second.pdf'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(instance.uploads.map((u) => u.fileName), ['First.pdf']);
  });

  testWidgets('tapping a completed upload opens its Document', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(7, title: 'Contract', mimeType: 'image/png'),
      ];
    final preferences = FakePreferenceStore();
    await UploadQueueStore(preferences).write(const [
      PersistedUploadItem(
        id: 'done-1',
        fileName: 'Contract.pdf',
        kind: PersistedUploadKind.processed,
        createdAtMs: 1000,
        documentId: 7,
      ),
    ]);
    await _openUploadsScreen(
      tester,
      instance: instance,
      preferences: preferences,
    );

    expect(find.text('Contract.pdf'), findsOneWidget);
    await tester.tap(find.text('Contract.pdf'));
    await tester.pumpAndSettle();

    expect(find.text('Contract'), findsWidgets);
  });

  testWidgets('with an upload-only key a stored upload row is not tappable', (
    tester,
  ) async {
    final instance = FakeInstance()..builtinHasLibraries = false;
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'upload'});
    final picker = FakeDocumentPicker([fakeUploadFile('Contract.pdf')]);
    await _openUploadsScreen(tester, instance: instance, picker: picker);

    await tester.tap(find.text('Upload file'));
    await tester.pumpAndSettle();

    final row = tester.widget<AppListItem>(
      find.ancestor(
        of: find.text('Contract.pdf'),
        matching: find.byType(AppListItem),
      ),
    );
    expect(row.onTap, isNull);
    await tester.tap(find.text('Contract.pdf'));
    await tester.pumpAndSettle();
    expect(find.text('Uploads'), findsOneWidget);
  });
}
