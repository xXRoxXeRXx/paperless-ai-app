import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_list_item.dart';

import '../../support/fake_credential_store.dart';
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
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(_credentials),
);

Future<void> _openConnectionDetails(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Connection details'), 100);
  await tester.ensureVisible(find.text('Connection details'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Connection details'));
  await tester.pumpAndSettle();
}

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
    await _startConnected(tester, instance);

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
    final scan = tester.widget<AppListItem>(
      find.ancestor(
        of: find.text('Scan paper'),
        matching: find.byType(AppListItem),
      ),
    );
    expect(scan.enabled, isFalse);
  });

  testWidgets('connection details show mode and Capabilities', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(
      scopes: {'read', 'chat'},
    );
    await _startConnected(tester, instance);

    await _openConnectionDetails(tester);

    expect(find.text('Built-in Archive'), findsOneWidget);
    expect(find.text('4.5.2'), findsOneWidget);
    expect(find.text('What this Instance allows'), findsOneWidget);
    expect(find.textContaining('Permission'), findsNothing);
    expect(find.text('Read documents'), findsOneWidget);
    expect(find.text('Not allowed by the API Key'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Family'), 100);
    expect(find.text('Household'), findsOneWidget);
    expect(find.text('Viewer'), findsOneWidget);
  });

  testWidgets('connection details in Companion Mode, in German', (
    tester,
  ) async {
    final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
    await _startConnected(tester, instance, locale: const Locale('de'));

    await tester.scrollUntilVisible(find.text('Verbindungsdetails'), 100);
    await tester.tap(find.text('Verbindungsdetails'));
    await tester.pumpAndSettle();

    expect(find.text('Companion-Modus'), findsOneWidget);
    expect(find.text('Was diese Instanz erlaubt'), findsOneWidget);
    expect(find.textContaining('Berechtigungen'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Im Companion-Modus gibt es keine Bibliotheken.'),
      100,
    );
  });

  testWidgets('checking again picks up a changed key', (tester) async {
    final instance = FakeInstance();
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await _startConnected(tester, instance);
    await _openConnectionDetails(tester);
    expect(find.text('Not allowed by the API Key'), findsNWidgets(3));

    instance.keys[FakeInstance.validKey] = const FakeApiKey();
    await tester.scrollUntilVisible(find.text('Check again'), 100);
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();

    expect(find.text('Not allowed by the API Key'), findsNothing);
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
