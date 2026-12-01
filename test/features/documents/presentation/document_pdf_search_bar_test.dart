import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/features/documents/presentation/document_pdf_search_bar.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

class _FakePdfSearchSession extends ChangeNotifier implements PdfSearchSession {
  int _matchCount = 0;
  int? _currentIndex;
  bool _isSearching = false;
  final List<({String query, bool immediately})> searches = [];
  int resetCalls = 0;

  @override
  int get matchCount => _matchCount;

  @override
  int? get currentIndex => _currentIndex;

  @override
  bool get isSearching => _isSearching;

  void setMatches(int count, {int? currentIndex, bool searching = false}) {
    _matchCount = count;
    _currentIndex = currentIndex;
    _isSearching = searching;
    notifyListeners();
  }

  @override
  void search(
    Pattern pattern, {
    bool immediately = false,
    int? startPageNumber,
    bool goToFirstMatch = true,
  }) {
    searches.add((query: pattern.toString(), immediately: immediately));
  }

  @override
  void reset() {
    resetCalls++;
    _matchCount = 0;
    _currentIndex = null;
    _isSearching = false;
    notifyListeners();
  }

  @override
  Future<void> nextMatch() async {
    if (_currentIndex != null && _currentIndex! + 1 < _matchCount) {
      _currentIndex = _currentIndex! + 1;
      notifyListeners();
    }
  }

  @override
  Future<void> previousMatch() async {
    if (_currentIndex != null && _currentIndex! > 0) {
      _currentIndex = _currentIndex! - 1;
      notifyListeners();
    }
  }
}

Future<void> _pumpBar(
  WidgetTester tester,
  _FakePdfSearchSession session, {
  VoidCallback? onClose,
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        cupertino.GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: DocumentPdfSearchBar(
          session: session,
          onClose: onClose ?? () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('typing a query searches and shows match count 1 / N', (
    tester,
  ) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);

    await tester.enterText(find.byType(SearchBar), 'invoice');
    await tester.pump();

    expect(session.searches.last, (query: 'invoice', immediately: false));

    session.setMatches(3, currentIndex: 0);
    await tester.pump();

    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('navigates between matches and disables buttons at boundaries', (
    tester,
  ) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);
    await tester.enterText(find.byType(SearchBar), 'tax');
    await tester.pump();

    session.setMatches(2, currentIndex: 0);
    await tester.pump();

    IconButton prevButton() => tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_up),
        matching: find.byType(IconButton),
      ),
    );
    IconButton nextButton() => tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_down),
        matching: find.byType(IconButton),
      ),
    );

    expect(find.text('1 / 2'), findsOneWidget);
    expect(prevButton().onPressed, isNull);
    expect(nextButton().onPressed, isNotNull);

    await tester.tap(find.byTooltip('Next match'));
    await tester.pump();

    expect(find.text('2 / 2'), findsOneWidget);
    expect(prevButton().onPressed, isNotNull);
    expect(nextButton().onPressed, isNull);

    await tester.tap(find.byTooltip('Previous match'));
    await tester.pump();

    expect(find.text('1 / 2'), findsOneWidget);
    expect(prevButton().onPressed, isNull);
    expect(nextButton().onPressed, isNotNull);
  });

  testWidgets('shows 0 / 0 with disabled navigation when nothing matches', (
    tester,
  ) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);
    await tester.enterText(find.byType(SearchBar), 'missing');
    await tester.pump();

    session.setMatches(0, currentIndex: null, searching: false);
    await tester.pump();

    expect(find.text('0 / 0'), findsOneWidget);
    final prev = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_up),
        matching: find.byType(IconButton),
      ),
    );
    final next = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_down),
        matching: find.byType(IconButton),
      ),
    );
    expect(prev.onPressed, isNull);
    expect(next.onPressed, isNull);
  });

  testWidgets('shows progress while searching before any match arrives', (
    tester,
  ) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);
    await tester.enterText(find.byType(SearchBar), 'contract');
    await tester.pump();

    // Immediately after typing (before the engine's debounce fires), show
    // progress instead of flashing 0 / 0.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('0 / 0'), findsNothing);

    session.setMatches(0, currentIndex: null, searching: true);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Matches found before the active match index is selected should also not
    // flash 0 / 0.
    session.setMatches(2, currentIndex: null, searching: true);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('0 / 0'), findsNothing);
  });

  testWidgets('submitting from keyboard searches immediately', (tester) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);
    await tester.enterText(find.byType(SearchBar), 'IBAN');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(session.searches.last, (query: 'IBAN', immediately: true));
  });

  testWidgets('clearing the query resets the session and hides match controls', (
    tester,
  ) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session);
    await tester.enterText(find.byType(SearchBar), 'total');
    await tester.pump();
    session.setMatches(4, currentIndex: 0);
    await tester.pump();

    expect(find.byKey(const ValueKey('pdf-search-nav-bar')), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();

    expect(session.resetCalls, greaterThanOrEqualTo(1));
    expect(find.byKey(const ValueKey('pdf-search-nav-bar')), findsNothing);
  });

  testWidgets('closing resets the session and calls onClose', (tester) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);
    var closed = false;

    await _pumpBar(tester, session, onClose: () => closed = true);
    await tester.enterText(find.byType(SearchBar), 'total');
    await tester.pump();

    await tester.tap(find.byTooltip('Close search'));
    await tester.pump();

    expect(session.resetCalls, 1);
    expect(closed, isTrue);
  });

  testWidgets('localizes search controls in German', (tester) async {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);

    await _pumpBar(tester, session, locale: const Locale('de'));
    await tester.enterText(find.byType(SearchBar), 'Rechnung');
    await tester.pump();
    session.setMatches(2, currentIndex: 0);
    await tester.pump();

    expect(find.text('Im Dokument suchen'), findsOneWidget);
    expect(find.byTooltip('Suche leeren'), findsOneWidget);
    expect(find.byTooltip('Suche schließen'), findsOneWidget);
    expect(find.byTooltip('Vorheriger Treffer'), findsOneWidget);
    expect(find.byTooltip('Nächster Treffer'), findsOneWidget);
  });
}
