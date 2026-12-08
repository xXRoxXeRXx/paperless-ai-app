import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/presentation/chat_answer_text.dart';
import 'package:paperless_ai/features/documents/data/document_passage.dart';
import 'package:paperless_ai/features/documents/presentation/document_pdf_view.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';
import '../../support/app_shell.dart';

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
  await openTab(tester, 'Chat');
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
  testWidgets('Sources sit in a row of chips with their number and title', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [_waterBill, _powerBill]),
        FakeSse.delta('You paid 40 EUR [1] and 60 EUR [2].'),
        FakeSse.done(),
      ];
    await _askArchive(tester, instance);

    Finder chip(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(ActionChip));
    expect(chip('Water bill'), findsOneWidget);
    expect(chip('Power bill'), findsOneWidget);
    expect(
      find.descendant(of: chip('Water bill'), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: chip('Power bill'), matching: find.text('2')),
      findsOneWidget,
    );
    // Compact: no heading, no passage under them.
    expect(find.text('Sources'), findsNothing);
    expect(find.text('Mar 14, 2026 · City Water'), findsNothing);
    expect(
      tester.getTopLeft(chip('Power bill')).dy,
      tester.getTopLeft(chip('Water bill')).dy,
    );
  });

  testWidgets('a long Source title ends in an ellipsis on one line', (
    tester,
  ) async {
    const long = FakeSemanticSource(
      8,
      title:
          'Annual statement of the municipal water works for the whole '
          'calendar year including all meter readings',
      score: 0.8,
    );
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [long]),
        FakeSse.delta('See [1].'),
        FakeSse.done(),
      ];
    await _askArchive(tester, instance);

    final title = tester.widget<Text>(find.text(long.title));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(
      tester.getSize(find.byType(ActionChip)).width,
      lessThan(tester.getSize(find.byType(Scaffold).first).width),
    );
  });

  testWidgets('tapping a Source chip previews it, and the preview opens its '
      'Document', (tester) async {
    final instance = _instanceAnswering();
    await _askArchive(tester, instance);

    await tester.tap(find.text('Water bill'));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('City Water')),
      findsOneWidget,
    );
    expect(find.byTooltip('Details'), findsNothing);

    await tester.tap(find.text('Open document'));
    await tester.pumpAndSettle();

    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.byTooltip('Details'), findsOneWidget);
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
    expect(find.byTooltip('Details'), findsNothing);
    expect(
      instance.requests.where((r) => r.uri.path == '/api/documents/8'),
      isEmpty,
    );

    await tester.tap(inSheet(find.text('Open document')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Water bill 2026'), findsOneWidget);
    expect(find.byTooltip('Details'), findsOneWidget);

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
    await tester.tap(find.text('Open document'));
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
      await tester.tap(find.text('Open document'));
      await tester.pumpAndSettle();

      expect(find.text('Document not available'), findsOneWidget);
      expect(
        find.text(
          'It may have been deleted, or your API Key can no longer read it.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
      expect(find.byTooltip('Details'), findsNothing);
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
      await tester.tap(find.text('Dokument öffnen'));
      await tester.pumpAndSettle();

      expect(find.text('Dokument nicht verfügbar'), findsOneWidget);
    });
  });

  group('Source passage handoff to DocumentDetailScreen', () {
    testWidgets('opening a PDF Source passes its page and snippet passage '
        'to DocumentPdfView', (tester) async {
      const citedSource = FakeSemanticSource(
        8,
        title: 'Water bill',
        score: 0.81,
        snippet: 'Annual water <mark>consumption</mark> 40 EUR',
        page: 3,
      );
      final instance = FakeInstance()
        ..documents = const [FakeDocument(8, title: 'Water bill 2026')]
        ..chatChunks = [
          FakeSse.sources(const [citedSource]),
          FakeSse.delta('You paid 40 EUR [1].'),
          FakeSse.done(),
        ];

      await _askArchive(tester, instance);

      await tester.tap(find.text('Water bill'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open document'));
      await tester.pumpAndSettle();

      final pdfView = tester.widget<DocumentPdfView>(
        find.byType(DocumentPdfView),
      );
      expect(
        pdfView.passage,
        const DocumentPassage(
          page: 3,
          snippet: 'Annual water <mark>consumption</mark> 40 EUR',
        ),
      );
    });

    testWidgets(
      'opening an image Source degrades cleanly to the image viewer',
      (tester) async {
        final instance = _instanceAnswering(
          documents: const [
            FakeDocument(8, title: 'Receipt photo', mimeType: 'image/png'),
          ],
        );

        await _askArchive(tester, instance);

        await tester.tap(find.text('Water bill'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open document'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('document-image-viewer')),
          findsOneWidget,
        );
        expect(find.byType(DocumentPdfView), findsNothing);
      },
    );
  });

  testWidgets('SourceMarker meets Android and iOS tap target guidelines '
      'without enlarging the badge layout', (tester) async {
    var tapped = false;
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SourceMarker(
                source: const ChatSource(
                  number: 1,
                  documentId: 8,
                  title: 'Water bill',
                  score: 0.81,
                ),
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      final badgeSize = tester.getSize(find.byType(SourceNumberBadge));
      final markerSize = tester.getSize(find.byType(SourceMarker));
      expect(markerSize, badgeSize);
      expect(badgeSize.height, lessThan(48));

      // Tapping outside the visible badge but within the 48dp hit area works.
      final center = tester.getCenter(find.byType(SourceMarker));
      await tester.tapAt(center + const Offset(0, 20));
      await tester.pump();
      expect(tapped, isTrue);
    } finally {
      semantics.dispose();
    }
  });
}
