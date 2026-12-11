import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/archive_chat.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_link_opener.dart';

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
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');

    stream.add(FakeSse.delta('## Tot'));
    await letAnswerArrive(tester);
    expect(_rich('Tot'), findsOneWidget);
    expect(find.textContaining('##', findRichText: true), findsNothing);

    stream.add(FakeSse.delta('als\n\n- **Water**: 40 EUR\n- *Power*: 60 EUR'));
    await letAnswerArrive(tester);
    expect(_rich('Totals'), findsOneWidget);
    expect(_rich('Water: 40 EUR'), findsOneWidget);
    expect(_rich('Power: 60 EUR'), findsOneWidget);
    expect(find.textContaining('**', findRichText: true), findsNothing);

    stream.add(FakeSse.delta('\n\n> Due in March\n\n`IBAN DE00`'));
    await letAnswerArrive(tester);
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
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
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

  testWidgets('full-width markers become Source badges too', (tester) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [_waterBill]),
        FakeSse.delta(
          'Paid 40 EUR 【1】, again ［1］ and 【１】.\n\n'
          'Not a Source: 【7】 and 【1',
        ),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(find.byTooltip('Source 1: Water bill'), findsNWidgets(3));
    expect(find.textContaining('【1】', findRichText: true), findsNothing);
    expect(
      find.textContaining('Not a Source: 【7】 and 【1', findRichText: true),
      findsOneWidget,
    );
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
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
    expect(
      find.textContaining('[99999999999999999999]', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets(
    'a marker cut in half while streaming becomes a badge once whole',
    (tester) async {
      final stream = StreamController<String>();
      final instance = FakeInstance()..chatStream = stream;
      await openArchiveChat(tester, instance);
      await sendChatQuestion(tester, 'What did I pay?');

      stream
        ..add(FakeSse.sources(const [_waterBill]))
        ..add(FakeSse.delta('- You paid 40 EUR [1'));
      await letAnswerArrive(tester);
      expect(find.byTooltip('Source 1: Water bill'), findsNothing);
      expect(_rich('You paid 40 EUR [1'), findsOneWidget);

      stream.add(FakeSse.delta('].'));
      await letAnswerArrive(tester);
      expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
      expect(find.textContaining('[1', findRichText: true), findsNothing);
    },
  );

  testWidgets('raw HTML in an answer is shown as text, not rendered', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('Paid <b>40 EUR</b>.'), FakeSse.done()];
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(_rich('Paid <b>40 EUR</b>.'), findsOneWidget);
  });

  testWidgets('the answer text can be selected', (tester) async {
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('You paid 40 EUR.'), FakeSse.done()];
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    expect(
      find.ancestor(
        of: _rich('You paid 40 EUR.'),
        matching: find.byType(SelectionArea),
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping an https link confirms with the URL before opening it', (
    tester,
  ) async {
    final links = FakeLinkOpener();
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.delta('See [the portal](https://example.com/bill).'),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance, links: links);
    await sendChatQuestion(tester, 'Where is my bill?');
    await tester.pumpAndSettle();

    await tester.tap(_rich('See the portal.'));
    await tester.pumpAndSettle();

    expect(find.text('Open link in browser?'), findsOneWidget);
    expect(find.textContaining('https://example.com/bill'), findsOneWidget);
    expect(links.opened, isEmpty);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(links.opened, isEmpty);

    await tester.tap(_rich('See the portal.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(links.opened, [Uri.parse('https://example.com/bill')]);
  });

  testWidgets('non-http links in an answer are ignored when tapped', (
    tester,
  ) async {
    final links = FakeLinkOpener();
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.delta('Click [bad](mailto:test@example.com).'),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance, links: links);
    await sendChatQuestion(tester, 'Any link?');
    await tester.pumpAndSettle();

    await tester.tap(_rich('Click bad.'));
    await tester.pumpAndSettle();

    expect(find.text('Open link in browser?'), findsNothing);
    expect(links.opened, isEmpty);
  });
}
