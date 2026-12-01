import 'dart:async';

import 'package:dio/dio.dart' show FormData, RequestOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_sheet_layout.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/presentation/upload_entry.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_document_picker.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected to [instance] and opens the upload form from home.
Future<void> _openUpload(
  WidgetTester tester,
  FakeInstance instance, {
  FakeDocumentPicker? picker,
  FakePreferenceStore? preferences,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    picker: picker,
    preferences: preferences,
  );
  await openFromAddDocumentFab(
    tester,
    locale.languageCode == 'de' ? 'Datei hochladen' : 'Upload file',
  );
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

/// Picks [label] in the open menu of a metadata chip. Taps the menu item,
/// not its text: a checked menu item lets its row take the tap.
Future<void> _pickInMenu(WidgetTester tester, String label) async {
  await tester.tap(
    find.ancestor(
      of: find.text(label).last,
      matching: find.byType(MenuItemButton),
    ),
  );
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

  testWidgets("shows each file's result: duplicate, rejected and failed", (
    tester,
  ) async {
    final instance = FakeInstance()
      ..uploadOutcome = (name) => switch (name) {
        'Copy.pdf' => FakeUploadOutcome.duplicate,
        'Movie.pdf' => FakeUploadOutcome.rejected,
        _ => FakeUploadOutcome.failed,
      };
    final picker = FakeDocumentPicker([
      fakeUploadFile('Copy.pdf'),
      fakeUploadFile('Movie.pdf'),
      fakeUploadFile('Broken.pdf'),
    ]);
    await _openUpload(tester, instance, picker: picker);
    await _chooseFiles(tester);
    await _upload(tester);

    expect(find.text('Already in your archive.'), findsOneWidget);
    expect(
      find.text('Rejected by the Instance: Unsupported file type'),
      findsOneWidget,
    );
    expect(find.text('The Instance could not store the file.'), findsOneWidget);
    // Only the failed file can be tried again.
    expect(find.text('Try again'), findsOneWidget);
    // The duplicate leads to the Document that already holds it.
    expect(find.text('Open document'), findsOneWidget);
  });

  testWidgets('a file whose answer was lost is retried with the same key, '
      'stored only once and still followed until processed', (tester) async {
    final instance = FakeInstance()..loseNextUploadAnswer = true;
    await _openUpload(tester, instance);
    final before = instance.documents.length;
    await _chooseFiles(tester);
    await _upload(tester);

    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Try again'), findsNothing);
    expect(find.text('Stored. Processing…'), findsOneWidget);
    expect(instance.documents.length, before + 1);
    final keys = instance.uploads.map((u) => u.idempotencyKey).toList();
    expect(keys, hasLength(2));
    expect(keys.first, isNotNull);
    expect(keys.last, keys.first);

    instance.setStatus(instance.documents.last.id, 'processed');
    await _nextPoll(tester);
    expect(find.text('Ready.'), findsOneWidget);
    expect(find.text('Open document'), findsOneWidget);
  });

  testWidgets('a retry after an error answer shows a genuine duplicate as '
      'a duplicate', (tester) async {
    // The Instance answered the first attempt with 500: nothing was stored,
    // so the duplicate on the retry is another Document, not this file.
    var failFirst = true;
    final instance = FakeInstance()
      ..failRequest = (request) {
        // Only the file upload itself, not the scope probe.
        if (request.data is! FormData || !failFirst) return null;
        failFirst = false;
        return 500;
      }
      ..uploadOutcome = (_) => FakeUploadOutcome.duplicate;
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);

    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Already in your archive.'), findsOneWidget);
    expect(find.text('Stored. Processing…'), findsNothing);
  });

  testWidgets('every file gets its own Idempotency-Key', (tester) async {
    final instance = FakeInstance();
    final picker = FakeDocumentPicker([
      fakeUploadFile('A.pdf'),
      fakeUploadFile('B.pdf'),
    ]);
    await _openUpload(tester, instance, picker: picker);
    await _chooseFiles(tester);
    await _upload(tester);

    final keys = instance.uploads.map((u) => u.idempotencyKey).toSet();
    expect(keys, hasLength(2));
  });

  testWidgets('shows the progress of a file while it is sent', (tester) async {
    final gate = Completer<void>();
    final instance = FakeInstance()..uploadGate = gate;
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await tester.tap(find.byKey(const Key('upload-start')));
    await tester.pump();
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('Uploading…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Stored. Processing…'), findsOneWidget);
  });

  for (final (status, message) in [
    ('failed', 'Stored, but processing failed on the Instance.'),
    ('skipped', 'Stored, but the Instance skipped processing.'),
  ]) {
    testWidgets('polling stops when processing is $status', (tester) async {
      final instance = FakeInstance();
      await _openUpload(tester, instance);
      await _chooseFiles(tester);
      await _upload(tester);
      await _nextPoll(tester);
      expect(find.text('Stored. Processing…'), findsOneWidget);

      instance.setStatus(instance.documents.last.id, status);
      await _nextPoll(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Open document'), findsNothing);

      final checks = _statusChecks(instance);
      await _nextPoll(tester);
      await _nextPoll(tester);
      expect(_statusChecks(instance), checks);
    });
  }

  testWidgets('repeated errors while checking the status stop the polling '
      'and let the user check again', (tester) async {
    final instance = FakeInstance();
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);

    instance.failRequest = (request) => _isStatusCheck(request) ? 502 : null;
    for (var i = 0; i < 20; i++) {
      await _nextPoll(tester);
    }
    // Backs off between the failed checks, then gives up.
    expect(_statusChecks(instance), lessThanOrEqualTo(4));
    final checks = _statusChecks(instance);
    for (var i = 0; i < 20; i++) {
      await _nextPoll(tester);
    }
    expect(_statusChecks(instance), checks);
    expect(
      find.text('Stored, but its status could not be checked.'),
      findsOneWidget,
    );

    instance
      ..failRequest = null
      ..setStatus(instance.documents.last.id, 'processed');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Ready.'), findsOneWidget);
    // The upload itself was not sent again.
    expect(instance.uploads, hasLength(1));
  });

  testWidgets('polling stops when processed', (tester) async {
    final instance = FakeInstance()..uploadedStatus = 'processed';
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);
    await _nextPoll(tester);
    expect(find.text('Ready.'), findsOneWidget);

    final checks = _statusChecks(instance);
    await _nextPoll(tester);
    await _nextPoll(tester);
    expect(_statusChecks(instance), checks);
  });

  testWidgets('polling pauses while the app is in the background and checks '
      'again on return', (tester) async {
    final instance = FakeInstance();
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final checks = _statusChecks(instance);
    instance.setStatus(instance.documents.last.id, 'processed');
    await _nextPoll(tester);
    await _nextPoll(tester);
    expect(_statusChecks(instance), checks);
    expect(find.text('Stored. Processing…'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Ready.'), findsOneWidget);
  });

  testWidgets('reopening the form checks a pending status again', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Away from the form for less than a polling round.
    instance.setStatus(instance.documents.last.id, 'processed');
    await openFromAddDocumentFab(tester, 'Upload file');

    expect(find.text('Ready.'), findsOneWidget);
  });

  testWidgets('a Document still processing when the app ended is checked '
      'on the next start, and the form tells the result', (tester) async {
    final instance = FakeInstance();
    final preferences = FakePreferenceStore();
    await _openUpload(tester, instance, preferences: preferences);
    await _chooseFiles(tester);
    await _upload(tester);
    expect(find.text('Stored. Processing…'), findsOneWidget);

    // The system ends the app; meanwhile the Instance finishes.
    await tester.pumpWidget(const SizedBox());
    instance.setStatus(instance.documents.last.id, 'processed');
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
      preferences: preferences,
    );

    await openFromAddDocumentFab(tester, 'Upload file');
    expect(find.text('Letter.pdf'), findsOneWidget);
    expect(find.text('Ready.'), findsOneWidget);

    // Nothing is left to check on the start after.
    await tester.pumpWidget(const SizedBox());
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
      preferences: preferences,
    );
    final checks = _statusChecks(instance);
    await _nextPoll(tester);
    expect(_statusChecks(instance), checks);
  });

  testWidgets('Companion Mode says processing continues in the archive and '
      'follows nothing', (tester) async {
    final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
    await _openUpload(tester, instance);
    await _chooseFiles(tester);

    expect(find.text('Library'), findsNothing);
    await _upload(tester);
    await _nextPoll(tester);

    expect(
      find.text('Sent to your archive. Processing continues there.'),
      findsOneWidget,
    );
    expect(_statusChecks(instance), 0);
    expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
  });

  testWidgets('the Built-in Archive offers the Libraries the user may add '
      'to, and sends the chosen one with the metadata', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [
        FakeLibrary(id: 1, name: 'Household', role: 'editor'),
        FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
        FakeLibrary(id: 4, name: 'Office', role: 'owner'),
      ];
    await _openUpload(tester, instance);
    await _chooseFiles(tester);

    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
    await _tapInForm(tester, find.byTooltip('Library'));
    expect(find.text('Office'), findsWidgets);
    expect(find.text('Family'), findsNothing);
    await _pickInMenu(tester, 'Office');

    await tester.enterText(find.byType(TextField), 'Electricity bill');
    await _tapInForm(tester, find.byTooltip('Correspondent'));
    await _pickInMenu(tester, 'ACME Corp');
    await _upload(tester);

    expect(instance.uploads.single.fields, {
      'title': ['Electricity bill'],
      'correspondent': ['ACME Corp'],
      'libraryId': ['4'],
    });
  });

  testWidgets('the Library is left to the Instance unless one is chosen', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await _upload(tester);

    expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
  });

  testWidgets('a Built-in Archive without Libraries offers no Library', (
    tester,
  ) async {
    final instance = FakeInstance()..builtinHasLibraries = false;
    await _openUpload(tester, instance);
    await _chooseFiles(tester);

    expect(find.text('Library'), findsNothing);
    await _upload(tester);
    expect(instance.uploads.single.fields.containsKey('libraryId'), isFalse);
  });

  testWidgets('a key without upload permission gets the form explained '
      'instead', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
    );

    _entry(tester).open([fakeUploadFile('Shared.pdf')]);
    await tester.pumpAndSettle();

    expect(
      find.text('Your API Key lacks the upload permission.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('upload-start')), findsNothing);
  });

  testWidgets('files from another source open the same form, once', (
    tester,
  ) async {
    final picker = FakeDocumentPicker();
    await pumpTestApp(
      tester,
      instance: FakeInstance(),
      store: FakeCredentialStore(_credentials),
      picker: picker,
    );

    _entry(tester).open([fakeUploadFile('Shared.pdf')]);
    await tester.pumpAndSettle();
    _entry(tester).open([fakeUploadFile('Scan.pdf')]);
    await tester.pumpAndSettle();

    expect(find.text('Shared.pdf'), findsOneWidget);
    expect(find.text('Scan.pdf'), findsOneWidget);
    expect(find.text('Upload 2 files'), findsOneWidget);
    expect(picker.opened, 0);
    // One form on top of home, not two.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Upload 2 files'), findsNothing);
    expect(find.text('Documents'), findsOneWidget);
  });

  testWidgets('a chosen file can be removed before the upload', (tester) async {
    final picker = FakeDocumentPicker([
      fakeUploadFile('A.pdf'),
      fakeUploadFile('B.pdf'),
    ]);
    final instance = FakeInstance();
    await _openUpload(tester, instance, picker: picker);
    await _chooseFiles(tester);

    await tester.tap(find.byTooltip('Remove file').first);
    await tester.pumpAndSettle();
    await _upload(tester);

    expect(instance.uploads.map((u) => u.fileName), ['B.pdf']);
  });

  testWidgets(
    'navigating away and returning preserves entered draft metadata',
    (tester) async {
      final instance = FakeInstance()
        ..libraries = const [
          FakeLibrary(id: 1, name: 'Household', role: 'editor'),
          FakeLibrary(id: 4, name: 'Office', role: 'owner'),
        ];
      await _openUpload(tester, instance);
      await _chooseFiles(tester);

      await _tapInForm(tester, find.byTooltip('Library'));
      await _pickInMenu(tester, 'Office');
      await tester.enterText(find.byType(TextField), 'Electricity bill');
      await _tapInForm(tester, find.text('Tags'));
      await tester.tap(find.text('Invoice'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await _tapInForm(tester, find.byTooltip('Correspondent'));
      await _pickInMenu(tester, 'ACME Corp');

      // Leave the upload screen and come back.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openFromAddDocumentFab(tester, 'Upload file');

      expect(find.text('Electricity bill'), findsOneWidget);
      expect(find.text('Office'), findsOneWidget);
      expect(find.text('Invoice'), findsOneWidget);
      expect(find.text('ACME Corp'), findsOneWidget);

      await _upload(tester);
      expect(instance.uploads.single.fields, {
        'title': ['Electricity bill'],
        'tags': ['Invoice'],
        'correspondent': ['ACME Corp'],
        'libraryId': ['4'],
      });
    },
  );

  testWidgets('receiving another shared file preserves entered draft metadata', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 4, name: 'Office', role: 'owner')];
    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(_credentials),
    );

    _entry(tester).open([fakeUploadFile('Shared.pdf')]);
    await tester.pumpAndSettle();

    await _tapInForm(tester, find.byTooltip('Library'));
    await _pickInMenu(tester, 'Office');
    await tester.enterText(find.byType(TextField), 'Quarterly report');
    await _tapInForm(tester, find.byTooltip('Correspondent'));
    await _pickInMenu(tester, 'ACME Corp');

    // Another shared file arrives while the form has draft files and metadata.
    _entry(tester).open([fakeUploadFile('Extra.pdf')]);
    await tester.pumpAndSettle();

    expect(find.text('Shared.pdf'), findsOneWidget);
    expect(find.text('Extra.pdf'), findsOneWidget);
    expect(find.text('Quarterly report'), findsOneWidget);
    expect(find.text('Office'), findsOneWidget);
    expect(find.text('ACME Corp'), findsOneWidget);

    await _upload(tester);
    expect(instance.uploads.map((u) => u.fileName), [
      'Shared.pdf',
      'Extra.pdf',
    ]);
    for (final upload in instance.uploads) {
      expect(upload.fields, {
        'title': ['Quarterly report'],
        'correspondent': ['ACME Corp'],
        'libraryId': ['4'],
      });
    }
  });

  testWidgets('picking more files after uploading starts with cleared '
      'metadata', (tester) async {
    final instance = FakeInstance();
    await _openUpload(tester, instance);
    await _chooseFiles(tester);
    await tester.enterText(find.byType(TextField), 'First upload');
    await _upload(tester);

    await tester.tap(find.text('Upload more'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    await _upload(tester);
    expect(instance.uploads.last.fields.containsKey('title'), isFalse);
  });

  testWidgets('German: the Companion Mode message', (tester) async {
    final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
    await _openUpload(tester, instance, locale: const Locale('de'));
    await tester.tap(find.text('Dateien auswählen'));
    await tester.pumpAndSettle();
    await _upload(tester);

    expect(
      find.text('An dein Archiv gesendet. Die Verarbeitung läuft dort weiter.'),
      findsOneWidget,
    );
  });

  group('Material 3 form', () {
    testWidgets('the chosen files and the ways to add more are rows of one '
        'segmented list, without cards', (tester) async {
      final picker = FakeDocumentPicker([
        fakeUploadFile('Letter.pdf'),
        fakeUploadFile('Receipt.jpg'),
      ]);
      await _openUpload(tester, FakeInstance(), picker: picker);
      await _chooseFiles(tester);

      final files = _segmentedListOf(find.text('Letter.pdf'));
      for (final row in ['Receipt.jpg', 'Choose files', 'Scan paper']) {
        expect(
          find.descendant(of: files, matching: find.text(row)),
          findsOneWidget,
        );
      }
      expect(find.byType(Card), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    });

    testWidgets('the details are rows showing their value, the Library '
        'among them', (tester) async {
      final instance = FakeInstance()
        ..libraries = const [FakeLibrary(id: 4, name: 'Office', role: 'owner')];
      await _openUpload(tester, instance);
      await _chooseFiles(tester);

      final details = _segmentedListOf(find.text('Date'));
      for (final (title, value) in [
        ('Library', 'Default'),
        ('Tags', 'Not set'),
        ('Correspondent', 'None'),
        ('Document type', 'None'),
      ]) {
        final row = find.ancestor(
          of: find.text(title),
          matching: find.byType(AppListItem),
        );
        expect(find.descendant(of: details, matching: row), findsOneWidget);
        expect(find.descendant(of: row, matching: find.text(value)), findsOne);
      }
      expect(find.byType(Chip), findsNothing);
    });

    testWidgets('chosen tags are named in the Tags row and sent with the '
        'file', (tester) async {
      final instance = FakeInstance();
      await _openUpload(tester, instance);
      await _chooseFiles(tester);

      await _tapInForm(tester, find.text('Tags'));
      await tester.tap(find.text('Invoice'));
      await tester.tap(find.text('Tax'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSheetLayout), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSheetLayout), findsNothing);

      final row = find.ancestor(
        of: find.text('Tags'),
        matching: find.byType(AppListItem),
      );
      expect(
        find.descendant(of: row, matching: find.text('Invoice, Tax')),
        findsOneWidget,
      );
      await _upload(tester);
      expect(instance.uploads.single.fields['tags'], ['Invoice', 'Tax']);
    });

    testWidgets('each sent file is a row of a segmented list', (tester) async {
      final picker = FakeDocumentPicker([fakeUploadFile('Letter.pdf')]);
      await _openUpload(tester, FakeInstance(), picker: picker);
      await _chooseFiles(tester);
      await _upload(tester);

      expect(
        find.descendant(
          of: _segmentedListOf(find.text('Stored. Processing…')),
          matching: find.text('Letter.pdf'),
        ),
        findsOneWidget,
      );
      expect(find.byType(Card), findsNothing);
    });
  });
}

/// The segmented list that holds [row].
Finder _segmentedListOf(Finder row) =>
    find.ancestor(of: row, matching: find.byType(AppSegmentedList));

/// How often the app asked for a Document's Processing Status.
int _statusChecks(FakeInstance instance) =>
    instance.requests.where(_isStatusCheck).length;

bool _isStatusCheck(RequestOptions request) =>
    request.method == 'GET' &&
    RegExp(r'/api/documents/\d+$').hasMatch(request.uri.path);

/// The upload entry point, as the share menu and the camera scan use it.
UploadEntry _entry(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first))
        .read(uploadEntryProvider);
