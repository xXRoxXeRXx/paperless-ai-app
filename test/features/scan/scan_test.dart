import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/presentation/upload_screen.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected and taps "Scan document" in the FAB menu on
/// home.
Future<void> _scanFromHome(
  WidgetTester tester, {
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakeInstance? instance,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    scanner: scanner,
    camera: camera,
  );
  await openFromAddDocumentFab(
    tester,
    locale.languageCode == 'de' ? 'Dokument scannen' : 'Scan document',
  );
}

/// Taps the continue button of the review and waits for the upload form.
Future<void> _continue(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('scan-continue')));
  await tester.pumpAndSettle();
}

/// The files waiting in the upload form.
List<UploadFile> _draft(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(UploadScreen)))
        .read(uploadControllerProvider)
        .draft;

Future<Uint8List> _bytesOf(UploadFile file) async {
  final chunks = await file.openRead().toList();
  return Uint8List.fromList([for (final c in chunks) ...c]);
}

void main() {
  testWidgets('scanned pages are reviewed, then arrive in the upload form as '
      'one PDF', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0), fakePage(1)],
    ]);
    await _scanFromHome(tester, scanner: scanner);

    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('Page 2'), findsOneWidget);

    await _continue(tester);

    expect(find.byType(UploadScreen), findsOneWidget);
    final draft = _draft(tester);
    expect(draft, hasLength(1));
    expect(draft.single.name, matches(RegExp(r'^Scan .+\.pdf$')));
    expect(draft.single.mimeType, 'application/pdf');
    final pdf = await tester.runAsync(() => _bytesOf(draft.single));
    expect(pageCountOf(pdf!), 2);
    expect(fakePagesIn(pdf), [0, 1]);
    expect(find.text(draft.single.name), findsOneWidget);
  });

  testWidgets('each scanned page is a row on its own list segment, without '
      'cards', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0), fakePage(1)],
    ]);
    await _scanFromHome(tester, scanner: scanner);

    for (final page in ['Page 1', 'Page 2']) {
      expect(
        find.ancestor(
          of: find.text(page),
          matching: find.byType(AppListSegment),
        ),
        findsOneWidget,
      );
    }
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('German: the PDF of a scan gets a German name', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0)],
    ]);
    await _scanFromHome(tester, scanner: scanner, locale: const Locale('de'));
    await _continue(tester);

    expect(_draft(tester).single.name, matches(RegExp(r'^Scan vom .+\.pdf$')));
  });

  testWidgets('pages can be moved, deleted and retaken before the PDF is '
      'built', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0), fakePage(1), fakePage(2)],
      [fakePage(3)],
    ]);
    await _scanFromHome(tester, scanner: scanner);

    await _pageAction(tester, 3, 'Move up');
    await _pageAction(tester, 1, 'Delete');
    expect(find.text('Page 3'), findsNothing);
    await _pageAction(tester, 2, 'Retake');
    expect(scanner.scans, [false, true]);

    await _continue(tester);
    final pdf = await tester.runAsync(() => _bytesOf(_draft(tester).single));
    expect(fakePagesIn(pdf!), [2, 3]);
  });

  testWidgets('the page menu items lead with their icons', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0), fakePage(1), fakePage(2)],
    ]);
    await _scanFromHome(tester, scanner: scanner);
    await tester.tap(find.byTooltip('Options for page 2'));
    await tester.pumpAndSettle();

    for (final (label, icon) in [
      ('Move up', Icons.arrow_upward),
      ('Move down', Icons.arrow_downward),
      ('Retake', Icons.photo_camera_outlined),
      ('Delete', Icons.delete_outline),
    ]) {
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text(label),
            matching: find.byType(MenuItemButton),
          ),
          matching: find.byIcon(icon),
        ),
        findsOneWidget,
        reason: label,
      );
    }
  });

  testWidgets('more pages can be added after the last one', (tester) async {
    final scanner = FakeDocumentScanner([
      [fakePage(0)],
      [fakePage(1), fakePage(2)],
    ]);
    await _scanFromHome(tester, scanner: scanner);

    await tester.tap(find.text('Add pages'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with 3 pages'), findsOneWidget);

    await _continue(tester);
    final pdf = await tester.runAsync(() => _bytesOf(_draft(tester).single));
    expect(pageCountOf(pdf!), 3);
    expect(fakePagesIn(pdf), [0, 1, 2]);
  });

  testWidgets('deleting every page leaves nothing to continue with', (
    tester,
  ) async {
    await _scanFromHome(
      tester,
      scanner: FakeDocumentScanner([
        [fakePage(0)],
      ]),
    );

    await _pageAction(tester, 1, 'Delete');

    expect(find.text('No pages left. Add pages to continue.'), findsOneWidget);
    expect(find.byKey(const Key('scan-continue')), findsNothing);
  });

  testWidgets('a cancelled scan stays on home', (tester) async {
    final scanner = FakeDocumentScanner([]);
    await _scanFromHome(tester, scanner: scanner);

    expect(scanner.scans, [false]);
    expect(find.text('Review scan'), findsNothing);
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets('leaving the review with pages asks before discarding them', (
    tester,
  ) async {
    await _scanFromHome(tester);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard scan?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Review scan'), findsNothing);
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets('a scan started in the upload form adds its PDF to that form', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
    );
    await openFromAddDocumentFab(tester, 'Upload file');

    await tester.tap(find.text('Scan paper'));
    await tester.pumpAndSettle();
    await _continue(tester);

    expect(_draft(tester), hasLength(1));
    expect(_draft(tester).single.name, endsWith('.pdf'));
    // Only one upload form: going back returns to home.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(UploadScreen), findsNothing);
  });

  group('camera permission', () {
    testWidgets('is explained before the system asks for it', (tester) async {
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(
        CameraAccess.notAsked,
        CameraAccess.granted,
      );
      await _scanFromHome(tester, scanner: scanner, camera: camera);

      expect(find.text('Camera access'), findsOneWidget);
      expect(camera.requests, 0);
      expect(scanner.scans, isEmpty);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(camera.requests, 1);
      expect(scanner.scans, [false]);
      expect(find.text('Page 1'), findsOneWidget);
    });

    testWidgets('is not asked for when the user cancels the explanation', (
      tester,
    ) async {
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(CameraAccess.notAsked);
      await _scanFromHome(tester, scanner: scanner, camera: camera);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(camera.requests, 0);
      expect(scanner.scans, isEmpty);
      expect(addDocumentFab, findsOneWidget);
    });

    testWidgets('denied earlier leads to the system settings', (tester) async {
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(CameraAccess.denied);
      await _scanFromHome(tester, scanner: scanner, camera: camera);

      expect(find.text('Camera access is off'), findsOneWidget);
      expect(scanner.scans, isEmpty);

      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();

      expect(camera.settingsOpened, 1);
      expect(find.text('Camera access is off'), findsNothing);
    });

    testWidgets('denied when asked leads to the system settings', (
      tester,
    ) async {
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(
        CameraAccess.notAsked,
        CameraAccess.denied,
      );
      await _scanFromHome(tester, scanner: scanner, camera: camera);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Camera access is off'), findsOneWidget);
      expect(scanner.scans, isEmpty);
    });

    testWidgets('denied to the scanner itself leads to the system settings', (
      tester,
    ) async {
      final camera = FakeCameraPermission();
      await _scanFromHome(
        tester,
        scanner: FakeDocumentScanner([null]),
        camera: camera,
      );

      expect(find.text('Camera access is off'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(camera.settingsOpened, 1);
    });
  });
}

/// Chooses [action] in the menu of page [number] of the review.
Future<void> _pageAction(WidgetTester tester, int number, String action) async {
  await tester.tap(find.byTooltip('Options for page $number'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}
