import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/scan/camera_permission.dart';
import 'package:paperless_ai/core/scan/document_scanner.dart';
import 'package:paperless_ai/features/upload/presentation/upload_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected and taps "Scan document" in the FAB menu on home.
Future<void> _scanFromHome(
  WidgetTester tester, {
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakeInstance? instance,
  FakeAppLogStore? logs,
  FakeClock? clock,
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    scanner: scanner,
    camera: camera,
    logs: logs,
    clock: clock,
  );
  await openFromAddDocumentFab(
    tester,
    locale.languageCode == 'de' ? 'Dokument scannen' : 'Scan document',
  );
}

void main() {
  testWidgets(
    'a scanned PDF uploads directly and stays on home with a snackbar',
    (tester) async {
      final instance = FakeInstance();
      final scanner = FakeDocumentScanner([fakeScannedPdf]);
      final clock = FakeClock()..now = DateTime(2026, 11, 26, 9, 42);
      await _scanFromHome(
        tester,
        instance: instance,
        scanner: scanner,
        clock: clock,
      );

      expect(find.byType(UploadScreen), findsNothing);
      expect(find.text('Uploading 1 file…'), findsOneWidget);

      final upload = instance.uploads.single;
      expect(upload.fileName, 'Scan 2026-11-26 0942.pdf');
      expect(upload.contentType, 'application/pdf');
      expect(upload.length, fakeScannedPdf.length);
    },
  );

  testWidgets('German: the PDF of a scan gets a German name', (tester) async {
    final instance = FakeInstance();
    final scanner = FakeDocumentScanner([fakeScannedPdf]);
    final clock = FakeClock()..now = DateTime(2026, 11, 26, 9, 42);
    await _scanFromHome(
      tester,
      instance: instance,
      scanner: scanner,
      clock: clock,
      locale: const Locale('de'),
    );

    expect(find.byType(UploadScreen), findsNothing);
    expect(instance.uploads.single.fileName, 'Scan vom 2026-11-26 0942.pdf');
  });

  testWidgets('a cancelled scan stays on home', (tester) async {
    final scanner = FakeDocumentScanner([]);
    await _scanFromHome(tester, scanner: scanner);

    expect(scanner.scans, 1);
    expect(find.byType(UploadScreen), findsNothing);
    expect(addDocumentFab, findsOneWidget);
  });

  testWidgets(
    'a scanner failure shows a snackbar, logs details, and stays on home',
    (tester) async {
      final logs = FakeAppLogStore();
      final scanner = FakeDocumentScanner([
        const DocumentScanException(
          'SCAN_FAILED: Unable to start document scanner\n'
          'details: GMS module missing',
        ),
      ]);
      await _scanFromHome(tester, scanner: scanner, logs: logs);

      expect(find.text('The scanner could not start.'), findsOneWidget);
      expect(find.byType(UploadScreen), findsNothing);
      expect(addDocumentFab, findsOneWidget);

      final entries = await logs.readAll();
      expect(entries, hasLength(1));
      expect(entries.single.level, AppLogLevel.error);
      expect(entries.single.tag, 'scan');
      expect(entries.single.detail, contains('SCAN_FAILED'));
      expect(entries.single.detail, contains('GMS module missing'));
    },
  );

  testWidgets('a scan started from the Uploads empty state uploads its PDF', (
    tester,
  ) async {
    final instance = FakeInstance();
    final clock = FakeClock()..now = DateTime(2026, 11, 26, 9, 42);
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(_credentials),
      clock: clock,
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uploads'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scan document'));
    await tester.pumpAndSettle();

    expect(find.text('Scan 2026-11-26 0942.pdf'), findsOneWidget);
    expect(instance.uploads.single.fileName, 'Scan 2026-11-26 0942.pdf');
  });

  testWidgets('a device without a camera says so and never asks for the '
      'camera or opens the scanner', (tester) async {
    final scanner = FakeDocumentScanner()..available = false;
    final camera = FakeCameraPermission(CameraAccess.notAsked);
    await _scanFromHome(tester, scanner: scanner, camera: camera);

    expect(
      find.text('This device has no camera the document scanner can use.'),
      findsOneWidget,
    );
    expect(find.text('Camera access'), findsNothing);
    expect(camera.requests, 0);
    expect(scanner.scans, 0);
  });

  testWidgets('German: a device without a camera says so', (tester) async {
    await _scanFromHome(
      tester,
      scanner: FakeDocumentScanner()..available = false,
      locale: const Locale('de'),
    );

    expect(
      find.text(
        'Dieses Gerät hat keine Kamera, die der Dokumentenscanner nutzen kann.',
      ),
      findsOneWidget,
    );
  });

  group('camera permission', () {
    testWidgets('is explained before the system asks for it', (tester) async {
      final instance = FakeInstance();
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(
        CameraAccess.notAsked,
        CameraAccess.granted,
      );
      await _scanFromHome(
        tester,
        instance: instance,
        scanner: scanner,
        camera: camera,
      );

      expect(find.text('Camera access'), findsOneWidget);
      expect(camera.requests, 0);
      expect(scanner.scans, 0);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(camera.requests, 1);
      expect(scanner.scans, 1);
      expect(instance.uploads, hasLength(1));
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
      expect(scanner.scans, 0);
      expect(addDocumentFab, findsOneWidget);
    });

    testWidgets('denied earlier leads to the system settings', (tester) async {
      final scanner = FakeDocumentScanner();
      final camera = FakeCameraPermission(CameraAccess.denied);
      await _scanFromHome(tester, scanner: scanner, camera: camera);

      expect(find.text('Camera access is off'), findsOneWidget);
      expect(scanner.scans, 0);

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
      expect(scanner.scans, 0);
    });

    testWidgets('denied to the scanner itself leads to the system settings', (
      tester,
    ) async {
      final camera = FakeCameraPermission();
      await _scanFromHome(
        tester,
        scanner: FakeDocumentScanner([const CameraAccessDenied()]),
        camera: camera,
      );

      expect(find.text('Camera access is off'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(camera.settingsOpened, 1);
    });
  });
}
