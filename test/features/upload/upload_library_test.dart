import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

const _twoWritable = [
  FakeLibrary(id: 1, name: 'Home', role: 'editor'),
  FakeLibrary(id: 2, name: 'Company', role: 'editor'),
];

/// Makes the screen tall enough to build every row of Settings at once.
void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _start(
  WidgetTester tester, {
  required FakeInstance instance,
  FakePreferenceStore? preferences,
  FakeDocumentPicker? picker,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  instance: instance,
  preferences: preferences,
  picker: picker,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

Future<void> _openUploads(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Uploads'));
  await tester.pumpAndSettle();
}

/// Opens the menu of the upload Library from [opener] and picks [choice].
Future<void> _choose(WidgetTester tester, Finder opener, String choice) async {
  await tester.tap(opener);
  await tester.pumpAndSettle();
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

void main() {
  group('Settings', () {
    testWidgets('offers the upload Library with two writable Libraries; the '
        'choice is kept for the Account', (tester) async {
      _tallScreen(tester);
      final preferences = FakePreferenceStore();
      await _start(
        tester,
        instance: FakeInstance()..libraries = _twoWritable,
        preferences: preferences,
      );
      await openSettings(tester);

      expect(find.text('Upload Library'), findsOneWidget);
      expect(find.text('Instance default'), findsOneWidget);

      await _choose(tester, find.text('Upload Library'), 'Company');

      expect(find.text('Company'), findsOneWidget);
      expect(
        await UploadLibraryStore(preferences).read(),
        const UploadLibrary(id: 2, name: 'Company'),
      );

      await _choose(tester, find.text('Upload Library'), 'Instance default');
      expect(await UploadLibraryStore(preferences).read(), isNull);
    });

    testWidgets('is hidden with only one writable Library', (tester) async {
      _tallScreen(tester);
      // Household (editor) and Family (viewer).
      await _start(tester, instance: FakeInstance());
      await openSettings(tester);

      expect(find.text('Upload Library'), findsNothing);
    });

    testWidgets('is hidden in Companion Mode', (tester) async {
      _tallScreen(tester);
      await _start(
        tester,
        instance: FakeInstance(archiveMode: FakeArchiveMode.paperless)
          ..libraries = _twoWritable,
      );
      await openSettings(tester);

      expect(find.text('Upload Library'), findsNothing);
    });

    testWidgets('marks a chosen Library that is no longer available, also '
        'with one writable Library left, so another can be picked', (
      tester,
    ) async {
      _tallScreen(tester);
      final preferences = FakePreferenceStore();
      await UploadLibraryStore(preferences)
          .write(const UploadLibrary(id: 9, name: 'Old'));
      await _start(tester, instance: FakeInstance(), preferences: preferences);
      await openSettings(tester);

      expect(find.text('Old (no longer available)'), findsOneWidget);

      await _choose(tester, find.text('Upload Library'), 'Instance default');
      expect(await UploadLibraryStore(preferences).read(), isNull);
    });
  });

  group('Uploads', () {
    testWidgets('names the target above the list, which changes the upload '
        'Library, and each entry names its Library', (tester) async {
      final instance = FakeInstance()..libraries = _twoWritable;
      final picker = FakeDocumentPicker([fakeUploadFile('Default.pdf')]);
      await _start(tester, instance: instance, picker: picker);
      await _openUploads(tester);

      await tester.tap(find.text('Upload file'));
      await tester.pumpAndSettle();

      expect(find.text('Target: Instance default'), findsOneWidget);
      expect(find.text('Library: Instance default'), findsOneWidget);

      await _choose(tester, find.text('Target: Instance default'), 'Company');
      expect(find.text('Target: Company'), findsOneWidget);

      picker.files = [fakeUploadFile('Invoice.pdf')];
      await tester.tap(addDocumentFab);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload file'));
      await tester.pumpAndSettle();

      expect(find.text('Library: Company'), findsOneWidget);
      expect(instance.uploads.last.fields['libraryId'], ['2']);
      expect(instance.uploads.first.fields.containsKey('libraryId'), isFalse);
    });

    testWidgets('the empty Uploads screen already names the target and '
        'changes it', (tester) async {
      final preferences = FakePreferenceStore();
      await _start(
        tester,
        instance: FakeInstance()..libraries = _twoWritable,
        preferences: preferences,
      );
      await _openUploads(tester);

      expect(find.text('No uploads yet'), findsOneWidget);
      expect(find.text('Target: Instance default'), findsOneWidget);

      await _choose(tester, find.text('Target: Instance default'), 'Home');

      expect(find.text('Target: Home'), findsOneWidget);
      expect(
        await UploadLibraryStore(preferences).read(),
        const UploadLibrary(id: 1, name: 'Home'),
      );
    });

    testWidgets('the empty Uploads screen names no target with one writable '
        'Library', (tester) async {
      await _start(tester, instance: FakeInstance());
      await _openUploads(tester);

      expect(find.text('No uploads yet'), findsOneWidget);
      expect(find.textContaining('Target:'), findsNothing);
    });

    testWidgets('an entry sent to the default Library in place of a chosen '
        'one says so', (tester) async {
      final preferences = FakePreferenceStore();
      await UploadLibraryStore(preferences)
          .write(const UploadLibrary(id: 9, name: 'Old'));
      final instance = FakeInstance()..libraries = _twoWritable;
      await _start(
        tester,
        instance: instance,
        preferences: preferences,
        picker: FakeDocumentPicker([fakeUploadFile('Letter.pdf')]),
      );
      await _openUploads(tester);

      await tester.tap(find.text('Upload file'));
      await tester.pumpAndSettle();

      expect(
        find.text('Instance default Library (Old not available)'),
        findsOneWidget,
      );
      expect(find.text('Target: Old (no longer available)'), findsOneWidget);
      expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
    });

    testWidgets('Companion Mode shows no target and no Library', (
      tester,
    ) async {
      await _start(
        tester,
        instance: FakeInstance(archiveMode: FakeArchiveMode.paperless),
        picker: FakeDocumentPicker([fakeUploadFile('Invoice.pdf')]),
      );
      await _openUploads(tester);

      await tester.tap(find.text('Upload file'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Target:'), findsNothing);
      expect(find.textContaining('Library'), findsNothing);
    });
  });
}
