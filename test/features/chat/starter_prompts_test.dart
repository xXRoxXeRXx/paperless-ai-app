import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

const _lease = FakeDocument(4, title: 'Lease', mimeType: 'image/png');

Future<void> _connect(
  WidgetTester tester,
  FakeInstance instance,
  Locale locale,
) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(_credentials),
);

Future<void> _openArchiveChat(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) async {
  await _connect(tester, instance, locale);
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Archiv-Chat' : 'Archive Chat'),
  );
  await tester.pumpAndSettle();
}

Future<void> _openDocumentChat(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) async {
  await _connect(tester, instance, locale);
  final german = locale.languageCode == 'de';
  await tester.tap(find.text(german ? 'Dokumente' : 'Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lease'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.byTooltip(german ? 'Zu diesem Dokument fragen' : 'Ask about this document'),
  );
  await tester.pumpAndSettle();
}

/// What the app asked the Instance at [path], in order.
List<Object?> _asked(FakeInstance instance, String path, String field) => [
  for (final r in instance.requests.where((r) => r.uri.path == path))
    (r.data as Map)[field],
];

void main() {
  testWidgets('an empty Archive Chat offers starter prompts about the '
      'archive, and tapping one asks it at once', (tester) async {
    final instance = FakeInstance();
    await _openArchiveChat(tester, instance);

    expect(find.text('Which bills are still open?'), findsOneWidget);
    expect(find.text('What did I pay for electricity last year?'), findsOneWidget);
    expect(find.text('Which contracts can I cancel soon?'), findsOneWidget);
    expect(find.text('Find my insurance policies'), findsOneWidget);

    await tester.tap(find.text('Which contracts can I cancel soon?'));
    await tester.pumpAndSettle();

    expect(_asked(instance, '/api/rag/chat', 'question'), [
      'Which contracts can I cancel soon?',
    ]);
    // The prompt is now the first question, and the starters are gone.
    expect(find.text('Which contracts can I cancel soon?'), findsOneWidget);
    expect(find.text('Which bills are still open?'), findsNothing);
  });
}
