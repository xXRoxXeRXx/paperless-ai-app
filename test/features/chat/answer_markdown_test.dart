import 'dart:async';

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

Future<void> _openChat(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Archive Chat'));
  await tester.pumpAndSettle();
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _arrive(tester);
}

Future<void> _arrive(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Finder _rich(String text) => find.text(text, findRichText: true);

const _waterBill = FakeSemanticSource(
  8,
  title: 'Water bill',
  score: 0.81,
  correspondent: 'City Water',
  created: '2026-03-14',
  snippet: 'Annual water <mark>consumption</mark> 40 EUR',
);

void main() {
  testWidgets('a streamed answer is formatted as Markdown while it arrives', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');

    stream.add(FakeSse.delta('## Tot'));
    await _arrive(tester);
    expect(_rich('Tot'), findsOneWidget);
    expect(find.textContaining('##', findRichText: true), findsNothing);

    stream.add(FakeSse.delta('als\n\n- **Water**: 40 EUR\n- *Power*: 60 EUR'));
    await _arrive(tester);
    expect(_rich('Totals'), findsOneWidget);
    expect(_rich('Water: 40 EUR'), findsOneWidget);
    expect(_rich('Power: 60 EUR'), findsOneWidget);
    expect(find.textContaining('**', findRichText: true), findsNothing);

    stream.add(FakeSse.delta('\n\n> Due in March\n\n`IBAN DE00`'));
    await _arrive(tester);
    expect(_rich('Due in March'), findsOneWidget);
    expect(_rich('IBAN DE00'), findsOneWidget);
    expect(find.textContaining('`', findRichText: true), findsNothing);
  });

  testWidgets('markers in lists, tables and quotes become Source badges', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [_waterBill]),
        FakeSse.delta(
          'Costs [1]:\n\n'
          '- Water 40 EUR [1]\n\n'
          '| Item | Cost |\n| --- | --- |\n| Water [1] | 40 EUR |\n\n'
          '> Billed yearly [1]\n\n'
          'Not a Source: [7], `[1]` and [1',
        ),
        FakeSse.done(),
      ];
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    // Prose, list item, table cell and quote: four badges, all tappable.
    expect(find.byTooltip('Source 1: Water bill'), findsNWidgets(4));
    expect(find.byTooltip(RegExp('Source 7')), findsNothing);
    // An unknown number, a marker in code and a half marker stay text.
    expect(
      find.textContaining('Not a Source: [7], [1] and [1', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Water 40 EUR', findRichText: true), findsOne);
  });

  testWidgets('a marker with a number too big to read stays text', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [_waterBill]),
        FakeSse.delta('Paid 40 EUR [99999999999999999999] [1].'),
        FakeSse.done(),
      ];
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
    expect(
      find.textContaining('[99999999999999999999]', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('a marker cut in half while streaming becomes a badge once whole', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');

    stream
      ..add(FakeSse.sources(const [_waterBill]))
      ..add(FakeSse.delta('- You paid 40 EUR [1'));
    await _arrive(tester);
    expect(find.byTooltip('Source 1: Water bill'), findsNothing);
    expect(_rich('You paid 40 EUR [1'), findsOneWidget);

    stream.add(FakeSse.delta('].'));
    await _arrive(tester);
    expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
    expect(find.textContaining('[1', findRichText: true), findsNothing);
  });

  testWidgets('raw HTML in an answer is shown as text, not rendered', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.delta('Paid <b>40 EUR</b>.'),
        FakeSse.done(),
      ];
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(_rich('Paid <b>40 EUR</b>.'), findsOneWidget);
  });

  testWidgets('the answer text can be selected', (tester) async {
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('You paid 40 EUR.'), FakeSse.done()];
    await _openChat(tester, instance);
    await _ask(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(
      find.ancestor(
        of: _rich('You paid 40 EUR.'),
        matching: find.byType(SelectionArea),
      ),
      findsOneWidget,
    );
  });
}
