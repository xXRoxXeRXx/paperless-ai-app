import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/search_history/search_history_store.dart';
import 'package:paperless_ai/features/documents/presentation/documents_search_header.dart';
import 'package:paperless_ai/features/documents/presentation/semantic_search_sheet.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

FakeInstance _instance() => FakeInstance()
  ..documents = const [
    FakeDocument(1, title: 'Invoice ACME'),
    FakeDocument(2, title: 'Rental contract'),
  ]
  ..semanticSources = const [
    FakeSemanticSource(9, title: 'Electricity bill', score: 0.87),
  ];

Future<void> _openApp(
  WidgetTester tester,
  FakeInstance instance,
  FakePreferenceStore preferences,
) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  instance: instance,
  preferences: preferences,
  store: FakeCredentialStore(_credentials),
);

Future<void> _openDocuments(
  WidgetTester tester,
  FakeInstance instance,
  FakePreferenceStore preferences,
) async {
  await _openApp(tester, instance, preferences);
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
}

Finder get _keywordField => find.descendant(
  of: find.byType(DocumentsSearchHeader),
  matching: find.byType(TextField),
);

Future<void> _focusKeywordField(WidgetTester tester) async {
  await tester.tap(_keywordField);
  await tester.pumpAndSettle();
}

Future<void> _keywordSearch(WidgetTester tester, String text) async {
  await tester.enterText(_keywordField, text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

/// A Recent Search row (not the text in a search field).
Finder _recent(String query) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is Text && w.data == query),
  matching: find.byKey(ValueKey('recent-search-$query')),
);

bool _isPage(RequestOptions r) =>
    r.uri.path == '/api/documents' && r.uri.queryParameters['count'] != 'false';

bool _isSemantic(RequestOptions r) =>
    r.method == 'POST' &&
    r.uri.path == '/api/rag/search' &&
    r.data is Map &&
    (r.data as Map).containsKey('query');

Future<void> _openSemanticSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Search by meaning'));
  await tester.pumpAndSettle();
}

Finder get _sheetField => find.descendant(
  of: find.byType(SemanticSearchSheet),
  matching: find.byType(TextField),
);

Future<void> _semanticSearch(WidgetTester tester, String text) async {
  await tester.enterText(_sheetField, text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

void main() {
  group('keyword Recent Searches', () {
    testWidgets('nothing extra shows while there are none', (tester) async {
      await _openDocuments(tester, _instance(), FakePreferenceStore());

      await _focusKeywordField(tester);

      expect(find.text('Recent searches'), findsNothing);
      expect(find.text('Rental contract'), findsOneWidget);
    });

    testWidgets('a submitted search is offered again, newest first, after a '
        'restart', (tester) async {
      final preferences = FakePreferenceStore();
      await _openDocuments(tester, _instance(), preferences);
      await _keywordSearch(tester, 'rental');
      await _keywordSearch(tester, '  invoice  ');

      // A restart: nothing of the first app's widgets is kept.
      await tester.pumpWidget(const SizedBox());
      await _openDocuments(tester, _instance(), preferences);
      await _focusKeywordField(tester);

      expect(find.text('Recent searches'), findsOneWidget);
      expect(_recent('invoice'), findsOneWidget);
      expect(_recent('rental'), findsOneWidget);
      expect(
        tester.getTopLeft(_recent('invoice')).dy,
        lessThan(tester.getTopLeft(_recent('rental')).dy),
      );
    });

    testWidgets('typing narrows them to the ones starting with the words', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      await SearchHistoryStore(preferences)
          .write(SearchKind.keyword, ['invoice', 'insurance', 'rental']);
      await _openDocuments(tester, _instance(), preferences);
      await _focusKeywordField(tester);

      await tester.enterText(_keywordField, 'IN');
      await tester.pumpAndSettle();

      expect(_recent('invoice'), findsOneWidget);
      expect(_recent('insurance'), findsOneWidget);
      expect(_recent('rental'), findsNothing);
    });

    testWidgets('tapping one searches it, shows the words in the field and '
        'puts it first', (tester) async {
      final instance = _instance();
      final preferences = FakePreferenceStore();
      await SearchHistoryStore(preferences)
          .write(SearchKind.keyword, ['rental', 'invoice']);
      await _openDocuments(tester, instance, preferences);
      await _focusKeywordField(tester);

      await tester.tap(_recent('invoice'));
      await tester.pumpAndSettle();

      expect(
        instance.requests.where(_isPage).last.uri.queryParameters['q'],
        'invoice',
      );
      expect(find.text('Recent searches'), findsNothing);
      expect(find.text('Invoice ACME'), findsOneWidget);
      expect(find.text('Rental contract'), findsNothing);
      expect(
        tester.widget<TextField>(_keywordField).controller!.text,
        'invoice',
      );
      expect(await SearchHistoryStore(preferences).read(SearchKind.keyword), [
        'invoice',
        'rental',
      ]);
    });

    testWidgets('one can be removed, and Clear removes them all', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      await SearchHistoryStore(preferences)
          .write(SearchKind.keyword, ['rental', 'invoice', 'tax']);
      await _openDocuments(tester, _instance(), preferences);
      await _focusKeywordField(tester);

      await tester.tap(
        find.descendant(
          of: _recent('invoice'),
          matching: find.byTooltip('Remove from recent searches'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_recent('invoice'), findsNothing);
      expect(_recent('rental'), findsOneWidget);
      expect(await SearchHistoryStore(preferences).read(SearchKind.keyword), [
        'rental',
        'tax',
      ]);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Recent searches'), findsNothing);
      expect(
        await SearchHistoryStore(preferences).read(SearchKind.keyword),
        isEmpty,
      );
    });

    testWidgets('a search from the Overview is kept too', (tester) async {
      final preferences = FakePreferenceStore();
      await _openApp(tester, _instance(), preferences);

      await tester.enterText(find.byType(TextField).first, 'contract');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(await SearchHistoryStore(preferences).read(SearchKind.keyword), [
        'contract',
      ]);
    });
  });

  group('semantic Recent Searches', () {
    testWidgets('the prompt shows while there are none', (tester) async {
      await _openDocuments(tester, _instance(), FakePreferenceStore());

      await _openSemanticSheet(tester);

      expect(find.text('Search by meaning'), findsWidgets);
      expect(find.text('Recent searches'), findsNothing);
    });

    testWidgets('a searched question is offered in the blank sheet, and '
        'tapping it searches it again', (tester) async {
      final instance = _instance();
      final preferences = FakePreferenceStore();
      await _openDocuments(tester, instance, preferences);
      await _openSemanticSheet(tester);
      await _semanticSearch(tester, 'power usage');
      await tester.tap(
        find.descendant(
          of: find.byType(SemanticSearchSheet),
          matching: find.byTooltip('Clear search'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recent searches'), findsOneWidget);
      expect(_recent('power usage'), findsOneWidget);

      await tester.tap(_recent('power usage'));
      await tester.pumpAndSettle();

      expect(instance.requests.where(_isSemantic), hasLength(2));
      expect(find.text('Electricity bill'), findsOneWidget);
      expect(
        tester.widget<TextField>(_sheetField).controller!.text,
        'power usage',
      );
    });

    testWidgets('words carried over from the keyword field are kept', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      await _openDocuments(tester, _instance(), preferences);
      await tester.enterText(_keywordField, 'energy');
      await tester.pumpAndSettle();

      await _openSemanticSheet(tester);

      expect(await SearchHistoryStore(preferences).read(SearchKind.semantic), [
        'energy',
      ]);
      expect(
        await SearchHistoryStore(preferences).read(SearchKind.keyword),
        isEmpty,
      );
    });

    testWidgets('one can be removed, and Clear removes them all', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      await SearchHistoryStore(preferences)
          .write(SearchKind.semantic, ['lease end', 'power usage']);
      await _openDocuments(tester, _instance(), preferences);
      await _openSemanticSheet(tester);

      await tester.tap(
        find.descendant(
          of: _recent('lease end'),
          matching: find.byTooltip('Remove from recent searches'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_recent('lease end'), findsNothing);
      expect(_recent('power usage'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Recent searches'), findsNothing);
      expect(
        await SearchHistoryStore(preferences).read(SearchKind.semantic),
        isEmpty,
      );
    });
  });
}
