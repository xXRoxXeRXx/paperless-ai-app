import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/app_tonal_icon.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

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
  await openTab(tester, 'Chat');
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
    find.byTooltip(
      german ? 'Zu diesem Dokument fragen' : 'Ask about this document',
    ),
  );
  await tester.pumpAndSettle();
}

/// What the app asked the Instance at [path], in order.
List<Object?> _asked(FakeInstance instance, String path, String field) => [
  for (final r in instance.requests.where((r) => r.uri.path == path))
    (r.data as Map)[field],
];

/// The starter prompt [prompt] is a row of a segmented list, led by a
/// tonal icon.
void _expectPromptRow(WidgetTester tester, String prompt) {
  final row = find.ancestor(
    of: find.text(prompt),
    matching: find.byType(ListTile),
  );
  expect(row, findsOneWidget);
  expect(
    find.descendant(of: row, matching: find.byType(AppTonalIcon)),
    findsOneWidget,
  );
  expect(
    find.ancestor(of: row, matching: find.byType(AppSegmentedList)),
    findsOneWidget,
  );
}

void main() {
  testWidgets('an empty Archive Chat offers starter prompts about the '
      'archive, and tapping one asks it at once', (tester) async {
    final instance = FakeInstance();
    await _openArchiveChat(tester, instance);

    expect(find.text('Which bills are still open?'), findsOneWidget);
    expect(
      find.text('What did I pay for electricity last year?'),
      findsOneWidget,
    );
    expect(find.text('Which contracts can I cancel soon?'), findsOneWidget);
    expect(find.text('Find my insurance policies'), findsOneWidget);
    _expectPromptRow(tester, 'Which bills are still open?');
    _expectPromptRow(tester, 'Find my insurance policies');
    // Headed like the Overview's greeting.
    expect(
      tester.widget<Text>(find.text('Ask your archive')).style?.fontSize,
      Theme.of(tester.element(find.text('Ask your archive')))
          .textTheme
          .headlineSmall
          ?.fontSize,
    );

    await tester.tap(find.text('Which contracts can I cancel soon?'));
    await tester.pumpAndSettle();

    expect(_asked(instance, '/api/rag/chat', 'question'), [
      'Which contracts can I cancel soon?',
    ]);
    // The prompt is now the first question, and the starters are gone.
    expect(find.text('Which contracts can I cancel soon?'), findsOneWidget);
    expect(find.text('Which bills are still open?'), findsNothing);
  });

  testWidgets('an empty Document Chat offers starter prompts about the '
      'Document, and tapping one asks it at once', (tester) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openDocumentChat(tester, instance);

    expect(find.text('Summarize this document'), findsOneWidget);
    expect(
      find.text('Which dates and deadlines does it name?'),
      findsOneWidget,
    );
    expect(find.text('Which amounts does it mention?'), findsOneWidget);
    expect(find.text('Who sent it, and what do they want?'), findsOneWidget);
    // Not the ones for the whole archive.
    expect(find.text('Which bills are still open?'), findsNothing);
    _expectPromptRow(tester, 'Summarize this document');
    _expectPromptRow(tester, 'Who sent it, and what do they want?');

    await tester.tap(find.text('Summarize this document'));
    await tester.pumpAndSettle();

    expect(_asked(instance, '/api/chat/document/4', 'message'), [
      'Summarize this document',
    ]);
    expect(find.text('Which amounts does it mention?'), findsNothing);
  });

  testWidgets('the starter prompts are in German when the app is', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openArchiveChat(tester, instance, locale: const Locale('de'));

    expect(find.text('Welche Rechnungen sind noch offen?'), findsOneWidget);
    expect(
      find.text('Was habe ich letztes Jahr für Strom bezahlt?'),
      findsOneWidget,
    );
    expect(
      find.text('Welche Verträge kann ich bald kündigen?'),
      findsOneWidget,
    );
    expect(find.text('Finde meine Versicherungspolicen'), findsOneWidget);

    await tester.tap(find.text('Welche Rechnungen sind noch offen?'));
    await tester.pumpAndSettle();
    expect(_asked(instance, '/api/rag/chat', 'question'), [
      'Welche Rechnungen sind noch offen?',
    ]);
  });

  testWidgets('the Document Chat starter prompts are in German when the app '
      'is', (tester) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openDocumentChat(tester, instance, locale: const Locale('de'));

    expect(find.text('Fasse dieses Dokument zusammen'), findsOneWidget);
    expect(find.text('Welche Termine und Fristen nennt es?'), findsOneWidget);
    expect(find.text('Welche Beträge werden genannt?'), findsOneWidget);
    expect(
      find.text('Wer hat es geschickt, und worum geht es?'),
      findsOneWidget,
    );
  });
}
