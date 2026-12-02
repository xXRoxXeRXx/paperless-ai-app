import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/document_passage.dart';
import 'package:paperless_ai/features/documents/presentation/document_pdf_passage.dart';
import 'package:paperless_ai/features/documents/presentation/document_pdf_search_bar.dart';

class _FakePdfSearchSession extends ChangeNotifier implements PdfSearchSession {
  int _matchCount = 0;
  int? _currentIndex;
  bool _isSearching = false;
  final List<
    ({
      Pattern pattern,
      bool immediately,
      int? startPageNumber,
      bool goToFirstMatch,
    })
  >
  searches = [];
  int resetCalls = 0;

  @override
  int get matchCount => _matchCount;

  @override
  int? get currentIndex => _currentIndex;

  @override
  bool get isSearching => _isSearching;

  void finishSearch({required int matches}) {
    _isSearching = false;
    _matchCount = matches;
    _currentIndex = matches > 0 ? 0 : null;
    notifyListeners();
  }

  @override
  void search(
    Pattern pattern, {
    bool immediately = false,
    int? startPageNumber,
    bool goToFirstMatch = true,
  }) {
    _isSearching = true;
    _matchCount = 0;
    _currentIndex = null;
    searches.add((
      pattern: pattern,
      immediately: immediately,
      startPageNumber: startPageNumber,
      goToFirstMatch: goToFirstMatch,
    ));
  }

  @override
  void reset() {
    resetCalls++;
    _isSearching = false;
    _matchCount = 0;
    _currentIndex = null;
    notifyListeners();
  }

  @override
  Future<void> nextMatch() async {}

  @override
  Future<void> previousMatch() async {}
}

void main() {
  test('jumps directly to clamped page when page metadata is provided', () {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);
    final jumped = <int>[];
    final nav = PdfPassageNavigator(session: session, goToPage: jumped.add);

    nav.apply(const DocumentPassage(page: 4), pageCount: 10);
    nav.apply(const DocumentPassage(page: 99), pageCount: 5);

    expect(jumped, [4, 5]);
    expect(session.searches, isEmpty);
  });

  test('runs immediate snippet search and stops once a match is found', () {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);
    final jumped = <int>[];
    final nav = PdfPassageNavigator(session: session, goToPage: jumped.add);

    nav.apply(
      const DocumentPassage(
        snippet:
            'The tenant agrees to pay the monthly rent of one thousand euros',
      ),
      pageCount: 6,
    );

    expect(jumped, isEmpty);
    expect(session.searches, hasLength(1));
    expect(session.searches.first.immediately, isTrue);
    expect(session.searches.first.startPageNumber, isNull);
    expect(session.searches.first.goToFirstMatch, isTrue);

    session.finishSearch(matches: 1);

    // Did not fall back to the shorter pattern after finding a match.
    expect(session.searches, hasLength(1));
  });

  test('falls back to shorter snippet pattern when first search finds 0 '
      'matches, and degrades cleanly when none match', () {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);
    final jumped = <int>[];
    final nav = PdfPassageNavigator(session: session, goToPage: jumped.add);

    nav.apply(
      const DocumentPassage(
        page: 3,
        snippet:
            'The tenant agrees to pay the monthly rent of one thousand euros',
      ),
      pageCount: 6,
    );

    expect(jumped, [3]);
    expect(session.searches, hasLength(1));
    expect(session.searches.first.startPageNumber, 3);
    // Explicit page stays authoritative: highlight without jumping away.
    expect(session.searches.first.goToFirstMatch, isFalse);

    // First pattern misses -> tries shorter fallback starting on page 3.
    session.finishSearch(matches: 0);
    expect(session.searches, hasLength(2));
    expect(session.searches.last.startPageNumber, 3);
    expect(session.searches.last.goToFirstMatch, isFalse);

    // Second pattern also misses -> stops without throwing or looping.
    session.finishSearch(matches: 0);
    expect(session.searches, hasLength(2));
  });

  test('cancel stops pending fallback attempts', () {
    final session = _FakePdfSearchSession();
    addTearDown(session.dispose);
    final nav = PdfPassageNavigator(session: session, goToPage: (_) {});

    nav.apply(
      const DocumentPassage(
        snippet:
            'The tenant agrees to pay the monthly rent of one thousand euros',
      ),
      pageCount: 6,
    );
    expect(session.searches, hasLength(1));

    nav.cancel();
    session.finishSearch(matches: 0);

    expect(session.searches, hasLength(1));
  });
}
