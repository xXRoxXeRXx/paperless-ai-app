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

const _waterBill = FakeSemanticSource(
  8,
  title: 'Water bill',
  score: 0.81,
  correspondent: 'City Water',
  created: '2026-03-14',
  snippet: 'Annual water <mark>consumption</mark> 40 EUR',
);

const _powerBill = FakeSemanticSource(
  9,
  title: 'Power bill',
  score: 0.7,
  correspondent: 'City Power',
  created: '2026-04-02',
);

/// Starts connected to [instance], opens the Archive Chat, asks one
/// question and lets its whole answer arrive.
Future<void> _askArchive(
  WidgetTester tester,
  FakeInstance instance, {
  String question = 'What did I pay for water?',
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Archiv-Chat' : 'Archive Chat'),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

FakeInstance _instanceAnswering({
  List<FakeDocument> documents = const [
    FakeDocument(8, title: 'Water bill 2026'),
  ],
}) => FakeInstance()
  ..documents = documents
  ..chatChunks = [
    FakeSse.sources(const [_waterBill]),
    FakeSse.delta('You paid 40 EUR [1].'),
    FakeSse.done(),
  ];

void main() {
  testWidgets('Sources sit in a compact row of cards that scrolls sideways', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [_waterBill, _powerBill]),
        FakeSse.delta('You paid 40 EUR [1] and 60 EUR [2].'),
        FakeSse.done(),
      ];
    await _askArchive(tester, instance);

    final row = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
    );
    expect(row, findsOneWidget);
    Finder inRow(Finder f) => find.descendant(of: row, matching: f);
    expect(inRow(find.text('Water bill')), findsOneWidget);
    expect(inRow(find.text('Power bill')), findsOneWidget);
    expect(inRow(find.text('1')), findsOneWidget);
    expect(inRow(find.text('2')), findsOneWidget);
    expect(inRow(find.text('Mar 14, 2026 · City Water')), findsOneWidget);
    expect(
      inRow(find.text('Annual water consumption 40 EUR', findRichText: true)),
      findsOneWidget,
    );
    // Compact: the cards share one line instead of stacking.
    expect(
      tester.getTopLeft(inRow(find.text('Power bill'))).dy,
      tester.getTopLeft(inRow(find.text('Water bill'))).dy,
    );
  });

  testWidgets('tapping a listed Source opens its Document', (tester) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance);

    await tester.tap(find.text('Water bill'));
    await tester.pumpAndSettle();

    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(
      instance.requests.where((r) => r.uri.path == '/api/documents/8'),
      isNotEmpty,
    );
  });

  testWidgets('tapping a marker previews its Source before opening it', (
    tester,
  ) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance);

    await tester.tap(find.byTooltip('Source 1: Water bill'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    expect(inSheet(find.text('Water bill')), findsOneWidget);
    expect(inSheet(find.text('City Water')), findsOneWidget);
    expect(inSheet(find.text('Mar 14, 2026')), findsOneWidget);
    expect(
      inSheet(find.text('Annual water consumption 40 EUR', findRichText: true)),
      findsOneWidget,
    );
    // Still in the conversation: nothing was fetched yet.
    expect(find.text('Details'), findsNothing);
    expect(
      instance.requests.where((r) => r.uri.path == '/api/documents/8'),
      isEmpty,
    );

    await tester.tap(inSheet(find.text('Open document')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('You paid 40 EUR', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the Source preview speaks German', (tester) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance, locale: const Locale('de'));

    await tester.tap(find.byTooltip('Quelle 1: Water bill'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dokument öffnen'));
    await tester.pumpAndSettle();

    expect(find.text('Water bill 2026'), findsOneWidget);
  });

  testWidgets('going back returns to the same place in the conversation', (
    tester,
  ) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance, question: 'First question');
    for (final question in ['Second question', 'Third question']) {
      await tester.enterText(find.byType(TextField), question);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }
    // Scroll back up to the first answer and open its Source.
    await tester.scrollUntilVisible(
      find.text('First question'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final scrolled = position.pixels;
    expect(scrolled, lessThan(position.maxScrollExtent));
    final firstSource = find.text('Water bill').first;
    await tester.tap(firstSource);
    await tester.pumpAndSettle();
    expect(find.text('Water bill 2026'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('First question'), findsOneWidget);
    expect(find.text('Second question'), findsOneWidget);
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels,
      scrolled,
    );
    expect(
      instance.requests.where((r) => r.uri.path == '/api/rag/chat'),
      hasLength(3),
    );
  });

  group('a Source the user may no longer read says it is not available', () {
    testWidgets('deleted since the answer', (tester) async {
      final instance = _instanceAnswering(documents: const []);
      await _askArchive(tester, instance);

      await tester.tap(find.text('Water bill'));
      await tester.pumpAndSettle();

      expect(find.text('Document not available'), findsOneWidget);
      expect(
        find.text(
          'It may have been deleted, or your API Key can no longer read it.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Details'), findsNothing);
    });

    testWidgets('in a Library the key may no longer read', (tester) async {
      final instance = _instanceAnswering()
        ..failRequest = (r) =>
            r.uri.path.startsWith('/api/documents/8') ? 403 : null;
      await _askArchive(tester, instance);

      await tester.tap(find.byTooltip('Source 1: Water bill'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open document'));
      await tester.pumpAndSettle();

      expect(find.text('Document not available'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You paid 40 EUR', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Water bill'), findsOneWidget);
    });

    testWidgets('in German', (tester) async {
      final instance = _instanceAnswering(documents: const []);
      await _askArchive(tester, instance, locale: const Locale('de'));

      await tester.tap(find.text('Water bill'));
      await tester.pumpAndSettle();

      expect(find.text('Dokument nicht verfügbar'), findsOneWidget);
    });
  });
}
