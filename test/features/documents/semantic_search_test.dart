import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_pill.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_screen.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openDocuments(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Future<void> _switchToSemantic(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Search by meaning'));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

bool _isSemantic(RequestOptions r) =>
    r.method == 'POST' &&
    r.uri.path == '/api/rag/search' &&
    r.data is Map &&
    (r.data as Map).containsKey('query');

/// Two passages; the fake answers the most relevant first.
FakeInstance _withSources() => FakeInstance()
  ..documents = const [FakeDocument(1, title: 'Keyword only')]
  ..semanticSources = const [
    FakeSemanticSource(
      8,
      title: 'Water bill',
      score: 0.41,
      snippet: 'Water consumption for the year',
    ),
    FakeSemanticSource(
      9,
      title: 'Electricity bill',
      score: 0.87,
      snippet: 'Your power usage in October',
    ),
  ];

void main() {
  testWidgets('with Libraries, semantic mode says it searches all of them', (
    tester,
  ) async {
    await _openDocuments(tester, _withSources());
    expect(find.text('Semantic search covers all libraries.'), findsNothing);

    await _switchToSemantic(tester);

    expect(find.text('Semantic search covers all libraries.'), findsOneWidget);
    expect(find.text('All libraries'), findsNothing);
  });

  testWidgets('Companion Mode has no Libraries to mention in semantic mode', (
    tester,
  ) async {
    await _openDocuments(
      tester,
      _withSources()..archiveMode = FakeArchiveMode.paperless,
    );

    await _switchToSemantic(tester);

    expect(find.text('Semantic search covers all libraries.'), findsNothing);
  });

  testWidgets(
    'the toggle switches to semantic search and shows results by relevance',
    (tester) async {
      final instance = _withSources();
      await _openDocuments(tester, instance);

      await _switchToSemantic(tester);
      await _search(tester, 'how much energy did I use');

      final sent = instance.requests.where(_isSemantic).single;
      expect((sent.data as Map)['query'], 'how much energy did I use');
      expect(find.text('Keyword only'), findsNothing);
      expect(find.text('Your power usage in October'), findsOneWidget);
      expect(find.text('Water consumption for the year'), findsOneWidget);
      final first = tester.getTopLeft(find.text('Electricity bill')).dy;
      final second = tester.getTopLeft(find.text('Water bill')).dy;
      expect(first, lessThan(second));
    },
  );

  testWidgets('semantic mode is marked by a selected "AI search" filter chip '
      'until switched back', (tester) async {
    await _openDocuments(tester, _withSources());
    expect(find.text('AI search'), findsNothing);

    await _switchToSemantic(tester);
    final chip = find.widgetWithText(FilterChip, 'AI search');
    expect(chip, findsOneWidget);
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    expect(find.byType(AppPill), findsNothing);

    await tester.tap(find.byTooltip('Search by keywords'));
    await tester.pumpAndSettle();
    expect(find.text('AI search'), findsNothing);
  });

  testWidgets('deselecting the "AI search" chip switches back to keywords', (
    tester,
  ) async {
    await _openDocuments(tester, _withSources());
    await _switchToSemantic(tester);

    await tester.tap(find.widgetWithText(FilterChip, 'AI search'));
    await tester.pumpAndSettle();

    expect(find.text('AI search'), findsNothing);
    expect(find.byTooltip('Search by meaning'), findsOneWidget);
    expect(find.byTooltip('Filters'), findsOneWidget);
  });

  testWidgets('a result looks like a Document row: correspondent above the '
      'title, the date beside it, the passage below, no pills', (tester) async {
    await _openDocuments(
      tester,
      FakeInstance()
        ..semanticSources = const [
          FakeSemanticSource(
            9,
            title: 'Electricity bill',
            score: 0.87,
            correspondent: 'City Power',
            snippet: 'Your power usage in October',
          ),
        ],
    );
    await _switchToSemantic(tester);
    await _search(tester, 'energy');

    expect(find.text('City Power'), findsOneWidget);
    expect(find.text('Oct 3'), findsOneWidget);
    expect(find.text('Your power usage in October'), findsOneWidget);
    expect(find.widgetWithText(AppPill, 'City Power'), findsNothing);
    final correspondentTop = tester.getTopLeft(find.text('City Power')).dy;
    final titleTop = tester.getTopLeft(find.text('Electricity bill')).dy;
    final passageTop = tester
        .getTopLeft(find.text('Your power usage in October'))
        .dy;
    expect(correspondentTop, lessThan(titleTop));
    expect(titleTop, lessThan(passageTop));
  });

  testWidgets('tapping a result opens its Document', (tester) async {
    await _openDocuments(tester, _withSources());
    await _switchToSemantic(tester);
    await _search(tester, 'energy');

    await tester.tap(find.text('Electricity bill'));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) => w is DocumentDetailScreen && w.documentId == 9,
      ),
      findsOneWidget,
    );
  });

  testWidgets('on a tablet a result opens beside the results', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    await _openDocuments(tester, _withSources());
    await _switchToSemantic(tester);
    await _search(tester, 'energy');

    await tester.tap(find.text('Electricity bill').first);
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) => w is DocumentDetailScreen && w.documentId == 9,
      ),
      findsOneWidget,
    );
    expect(find.text('Water bill'), findsOneWidget);
  });

  testWidgets('the toggle is hidden when the key lacks the chat permission', (
    tester,
  ) async {
    final instance = FakeInstance(
      keys: {
        FakeInstance.validKey: const FakeApiKey(scopes: {'read'}),
      },
    );

    await _openDocuments(tester, instance);

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('Search by meaning'), findsNothing);
  });

  testWidgets('the toggle is hidden when the Instance has RAG switched off', (
    tester,
  ) async {
    await _openDocuments(tester, FakeInstance(ragEnabled: false));

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('Search by meaning'), findsNothing);
  });

  group('errors are shown clearly', () {
    testWidgets('RAG switched off on the Instance', (tester) async {
      final instance = _withSources();
      await _openDocuments(tester, instance);
      await _switchToSemantic(tester);
      instance.ragEnabled = false;

      await _search(tester, 'energy');

      expect(find.text('Search failed'), findsOneWidget);
      expect(
        find.text(
          'Semantic search is switched off on your Paperless-AI Instance.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('rate limited', (tester) async {
      final instance = _withSources();
      await _openDocuments(tester, instance);
      await _switchToSemantic(tester);
      instance.keys[FakeInstance.validKey] = instance
          .keys[FakeInstance.validKey]!
          .copyWith(rateLimited: true);

      await _search(tester, 'energy');

      expect(find.text('Search failed'), findsOneWidget);
      expect(
        find.text(
          'Too many requests with this API Key. Try again in 12 seconds.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('network failure, then try again', (tester) async {
      final instance = _withSources();
      await _openDocuments(tester, instance);
      await _switchToSemantic(tester);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await _search(tester, 'energy');

      expect(find.text('Search failed'), findsOneWidget);
      expect(find.textContaining('cannot be reached'), findsOneWidget);
      expect(find.text('Electricity bill'), findsNothing);

      instance.networkFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Electricity bill'), findsOneWidget);
    });
  });

  testWidgets(
    'semantic mode hides filters, sort and Library, which it cannot apply',
    (tester) async {
      await _openDocuments(tester, _withSources());
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(find.text('All libraries'), findsOneWidget);

      await _switchToSemantic(tester);

      expect(find.byTooltip('Filters'), findsNothing);
      expect(find.byTooltip('Sort'), findsNothing);
      expect(find.text('All libraries'), findsNothing);
      expect(find.text('Search by meaning'), findsOneWidget);
    },
  );

  testWidgets('switching back searches the same words by keyword', (
    tester,
  ) async {
    final instance = _withSources()
      ..documents = const [
        FakeDocument(1, title: 'Energy contract'),
        FakeDocument(2, title: 'Rental contract'),
      ];
    await _openDocuments(tester, instance);
    await _switchToSemantic(tester);
    await _search(tester, 'energy');

    await tester.tap(find.byTooltip('Search by keywords'));
    await tester.pumpAndSettle();

    expect(find.text('Energy contract'), findsOneWidget);
    expect(find.text('Rental contract'), findsNothing);
    expect(find.text('Electricity bill'), findsNothing);
    expect(find.byTooltip('Filters'), findsOneWidget);
  });
}
