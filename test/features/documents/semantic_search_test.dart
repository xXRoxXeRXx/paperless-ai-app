import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/features/documents/presentation/document_detail_screen.dart';
import 'package:paperless_ai/features/documents/presentation/semantic_search_sheet.dart';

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

Future<void> _openSemanticSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Search by meaning'));
  await tester.pumpAndSettle();
}

Finder get _sheetSearchField => find.descendant(
  of: find.byType(SemanticSearchSheet),
  matching: find.byType(TextField),
);

Future<void> _searchInSheet(WidgetTester tester, String text) async {
  await tester.enterText(_sheetSearchField, text);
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
  testWidgets('with Libraries, the RAG sheet says it searches all of them', (
    tester,
  ) async {
    await _openDocuments(tester, _withSources());
    expect(find.text('Semantic search covers all libraries.'), findsNothing);

    await _openSemanticSheet(tester);

    expect(find.byType(SemanticSearchSheet), findsOneWidget);
    expect(find.text('Semantic search covers all libraries.'), findsOneWidget);
  });

  testWidgets('Companion Mode has no Libraries to mention in the RAG sheet', (
    tester,
  ) async {
    await _openDocuments(
      tester,
      _withSources()..archiveMode = FakeArchiveMode.paperless,
    );

    await _openSemanticSheet(tester);

    expect(find.byType(SemanticSearchSheet), findsOneWidget);
    expect(find.text('Semantic search covers all libraries.'), findsNothing);
  });

  testWidgets(
    'the inline icon opens the RAG sheet and shows results by relevance',
    (tester) async {
      final instance = _withSources();
      await _openDocuments(tester, instance);

      // RAG icon sits in the SliverAppBar outside the search pill, to its right.
      final searchField = find.byType(AppSearchField);
      final ragButton = find.byTooltip('Search by meaning');
      expect(
        find.descendant(of: find.byType(SliverAppBar), matching: ragButton),
        findsOneWidget,
      );
      expect(
        find.descendant(of: searchField, matching: ragButton),
        findsNothing,
      );
      expect(
        tester.getRect(ragButton).left,
        greaterThanOrEqualTo(tester.getRect(searchField).right),
      );

      await _openSemanticSheet(tester);
      await _searchInSheet(tester, 'how much energy did I use');

      final sent = instance.requests.where(_isSemantic).single;
      expect((sent.data as Map)['query'], 'how much energy did I use');
      expect(find.text('Your power usage in October'), findsOneWidget);
      expect(find.text('Water consumption for the year'), findsOneWidget);
      final first = tester.getTopLeft(find.text('Electricity bill')).dy;
      final second = tester.getTopLeft(find.text('Water bill')).dy;
      expect(first, lessThan(second));
    },
  );

  testWidgets('typed text in the main search bar is carried over and searched '
      'immediately when opening the RAG sheet', (tester) async {
    final instance = _withSources();
    await _openDocuments(tester, instance);

    await tester.enterText(find.byType(TextField), 'energy');
    await tester.pumpAndSettle();
    // Both clear button and RAG icon are visible inside the SearchBar.
    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(find.byTooltip('Search by meaning'), findsOneWidget);

    await _openSemanticSheet(tester);

    final sent = instance.requests.where(_isSemantic).single;
    expect((sent.data as Map)['query'], 'energy');
    expect(find.text('Electricity bill'), findsOneWidget);
    expect(find.text('Water bill'), findsOneWidget);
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
    await _openSemanticSheet(tester);
    await _searchInSheet(tester, 'energy');

    final sheet = find.byType(SemanticSearchSheet);
    final correspondent = find.descendant(
      of: sheet,
      matching: find.text('City Power'),
    );
    final title = find.descendant(
      of: sheet,
      matching: find.text('Electricity bill'),
    );
    final date = find.descendant(of: sheet, matching: find.text('Oct 3'));
    final passage = find.descendant(
      of: sheet,
      matching: find.text('Your power usage in October'),
    );
    expect(correspondent, findsOneWidget);
    expect(date, findsOneWidget);
    expect(passage, findsOneWidget);
    final correspondentTop = tester.getTopLeft(correspondent).dy;
    final titleTop = tester.getTopLeft(title).dy;
    final passageTop = tester.getTopLeft(passage).dy;
    expect(correspondentTop, lessThan(titleTop));
    expect(titleTop, lessThan(passageTop));
  });

  testWidgets('tapping a result closes the sheet and opens its Document', (
    tester,
  ) async {
    await _openDocuments(tester, _withSources());
    await _openSemanticSheet(tester);
    await _searchInSheet(tester, 'energy');

    await tester.tap(find.text('Electricity bill'));
    await tester.pumpAndSettle();

    expect(find.byType(SemanticSearchSheet), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is DocumentDetailScreen && w.documentId == 9,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'on a tablet tapping a result closes the sheet and opens it beside the list',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.reset);
      await _openDocuments(tester, _withSources());
      await _openSemanticSheet(tester);
      await _searchInSheet(tester, 'energy');

      await tester.tap(find.text('Electricity bill').first);
      await tester.pumpAndSettle();

      expect(find.byType(SemanticSearchSheet), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is DocumentDetailScreen && w.documentId == 9,
        ),
        findsOneWidget,
      );
      expect(find.text('Keyword only'), findsOneWidget);
    },
  );

  testWidgets('the RAG icon is hidden when the key lacks the chat permission', (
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

  testWidgets('the RAG icon is hidden when the Instance has RAG switched off', (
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
      await _openSemanticSheet(tester);
      instance.ragEnabled = false;

      await _searchInSheet(tester, 'energy');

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
      await _openSemanticSheet(tester);
      instance.keys[FakeInstance.validKey] = instance
          .keys[FakeInstance.validKey]!
          .copyWith(rateLimited: true);

      await _searchInSheet(tester, 'energy');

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
      await _openSemanticSheet(tester);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await _searchInSheet(tester, 'energy');

      expect(find.text('Search failed'), findsOneWidget);
      expect(find.textContaining('cannot be reached'), findsOneWidget);
      expect(find.text('Electricity bill'), findsNothing);

      instance.networkFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Electricity bill'), findsOneWidget);
    });
  });
}
