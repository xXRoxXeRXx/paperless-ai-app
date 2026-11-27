import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Starts the app already connected to [instance], on the Overview.
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  FakeDocumentScanner? scanner,
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  scanner: scanner,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

void main() {
  testWidgets('Capabilities that allow uploading show the Speed-Dial '
      'button, closed', (tester) async {
    await _startConnected(tester, FakeInstance());

    expect(overviewSpeedDial, findsOneWidget);
    expect(find.byTooltip('Add a document'), findsOneWidget);
    expect(find.text('Scan paper'), findsNothing);
    expect(find.text('Upload'), findsNothing);
    expect(find.text('Quick actions'), findsNothing);
  });

  testWidgets('tapping it shows "Scan paper" and "Upload" over a dimmed '
      'backdrop; tapping again closes it', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.tap(overviewSpeedDial);
    await tester.pumpAndSettle();

    expect(find.text('Scan paper'), findsOneWidget);
    expect(find.text('Upload'), findsOneWidget);
    expect(overviewSpeedDialBackdrop, findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(overviewSpeedDial);
    await tester.pumpAndSettle();
    expect(find.text('Scan paper'), findsNothing);
    expect(overviewSpeedDialBackdrop, findsNothing);
  });

  testWidgets('tapping the backdrop closes it', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.tap(overviewSpeedDial);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 200));
    await tester.pumpAndSettle();

    expect(find.text('Upload'), findsNothing);
    expect(overviewSpeedDialBackdrop, findsNothing);
  });

  testWidgets('"Upload" closes it and opens the upload form', (tester) async {
    await _startConnected(tester, FakeInstance());

    await openFromSpeedDial(tester, 'Upload');

    expect(find.text('Choose files'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Upload'), findsNothing, reason: 'closed again');
    expect(overviewSpeedDialBackdrop, findsNothing);
  });

  testWidgets('"Scan paper" closes it and starts a scan', (tester) async {
    final scanner = FakeDocumentScanner([]);
    await _startConnected(tester, FakeInstance(), scanner: scanner);

    await openFromSpeedDial(tester, 'Scan paper');

    expect(scanner.scans, [false]);
    expect(find.text('Scan paper'), findsNothing);
    expect(overviewSpeedDialBackdrop, findsNothing);
  });

  testWidgets('an API Key whose Capabilities exclude uploading gets no '
      'Speed-Dial button', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await _startConnected(tester, instance);

    expect(overviewSpeedDial, findsNothing);
    expect(find.text('Scan paper'), findsNothing);
    expect(find.text('Upload'), findsNothing);
  });

  testWidgets('a Built-in Archive without a writable Library gets no '
      'Speed-Dial button', (tester) async {
    final instance = FakeInstance()
      ..libraries = const [FakeLibrary(id: 3, name: 'Family', role: 'viewer')];
    await _startConnected(tester, instance);

    expect(overviewSpeedDial, findsNothing);
  });

  testWidgets('German: the actions are translated', (tester) async {
    await _startConnected(tester, FakeInstance(), locale: const Locale('de'));

    expect(find.byTooltip('Dokument hinzufügen'), findsOneWidget);
    await tester.tap(overviewSpeedDial);
    await tester.pumpAndSettle();
    expect(find.text('Papier scannen'), findsOneWidget);
    expect(find.text('Hochladen'), findsOneWidget);
    expect(find.byTooltip('Schließen'), findsOneWidget);
  });
}
