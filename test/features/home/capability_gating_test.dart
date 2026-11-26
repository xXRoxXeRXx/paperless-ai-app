import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_document_scanner.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// Starts the app already connected to [instance].
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  FakeDocumentScanner? scanner,
}) => pumpTestApp(
  tester,
  locale: locale,
  scanner: scanner,
  instance: instance,
  store: FakeCredentialStore(_credentials),
);

void main() {
  testWidgets('Built-in Archive with a full key offers chat, upload and '
      'Libraries', (tester) async {
    await _startConnected(tester, FakeInstance());

    expect(find.text('Archive Chat'), findsOneWidget);
    expect(find.text('Ask questions across your documents.'), findsOneWidget);
    expect(find.text('Upload'), findsOneWidget);
    expect(find.text('Add documents to your archive.'), findsOneWidget);
    expect(find.text('Libraries'), findsOneWidget);
  });

  testWidgets('Companion Mode hides Libraries and explains disabled chat', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..archiveMode = FakeArchiveMode.paperless
      ..ragEnabled = false;
    await _startConnected(tester, instance);

    expect(find.text('Chat is switched off on this Instance.'), findsOneWidget);
    expect(find.text('Libraries'), findsNothing);
  });

  testWidgets('a read-only key gets chat, upload and scan explained', (
    tester,
  ) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    final scanner = FakeDocumentScanner();
    await _startConnected(tester, instance, scanner: scanner);

    expect(
      find.text('Your API Key lacks the chat permission.'),
      findsOneWidget,
    );
    // Said once: the scan entry below upload is disabled with it.
    expect(
      find.text('Your API Key lacks the upload permission.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Scan paper'), 100);
    await tester.tap(find.text('Scan paper'));
    await tester.pumpAndSettle();
    expect(scanner.scans, isEmpty, reason: 'the scan tile is disabled');
  });

  testWidgets('full connection details live in the Settings tab; the '
      'Overview hero only summarises them', (tester) async {
    await _startConnected(tester, FakeInstance());

    await tester.scrollUntilVisible(find.text('Scan paper'), 100);
    await tester.pumpAndSettle();
    expect(find.text('Connection details'), findsNothing);
    expect(find.text('Disconnect'), findsNothing);
  });

  testWidgets('a rate limit during the check shows the retry delay', (
    tester,
  ) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      rateLimited: true,
      retryAfterSeconds: 12,
    );
    await _startConnected(tester, instance);

    expect(
      find.text('Could not check what this Instance allows'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Too many requests with this API Key. Try again in 12 seconds.',
      ),
      findsOneWidget,
    );

    instance.keys[FakeInstance.validKey] = const FakeApiKey();
    await tester.tap(find.text('Check again').first);
    await tester.pumpAndSettle();

    expect(find.text('Archive Chat'), findsOneWidget);
  });
}
