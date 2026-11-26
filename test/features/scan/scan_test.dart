import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/presentation/upload_screen.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts connected and taps the scan entry on home.
Future<void> _scanFromHome(
  WidgetTester tester, {
  FakeDocumentScanner? scanner,
  FakeCameraPermission? camera,
  FakeInstance? instance,
}) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
    scanner: scanner,
    camera: camera,
  );
  final entry = find.text('Scan paper');
  await tester.scrollUntilVisible(entry, 100);
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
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
}
