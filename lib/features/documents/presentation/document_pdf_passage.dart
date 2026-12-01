import '../data/document_passage.dart';
import 'document_pdf_search_bar.dart';

/// Navigates a PDF viewer to a [DocumentPassage]: jumps directly to the
/// Source's page when available and runs a best-effort snippet search with
/// shorter fallbacks so the passage is highlighted.
class PdfPassageNavigator {
  PdfPassageNavigator({required this.session, required this.goToPage});

  final PdfSearchSession session;
  final void Function(int page) goToPage;

  List<RegExp> _patterns = const [];
  int _attempt = 0;
  int? _startPage;
  bool _listening = false;

  /// Applies [passage] once the PDF document has loaded [pageCount] pages.
  void apply(DocumentPassage passage, {required int pageCount}) {
    cancel();
    if (pageCount < 1 || passage.isEmpty) return;

    final targetPage = passage.clampedPage(pageCount);
    if (targetPage != null) {
      goToPage(targetPage);
    }

    final patterns = passage.searchPatterns();
    if (patterns.isEmpty) return;

    _patterns = patterns;
    _attempt = 0;
    _startPage = targetPage;
    _attach();
    session.search(
      _patterns[0],
      immediately: true,
      startPageNumber: _startPage,
      goToFirstMatch: _startPage == null,
    );
  }

  /// Stops any pending fallback attempts (for example when the user opens
  /// manual search or the viewer disposes).
  void cancel() {
    _detach();
    _patterns = const [];
    _attempt = 0;
    _startPage = null;
  }

  void _attach() {
    if (_listening) return;
    _listening = true;
    session.addListener(_onSessionChanged);
  }

  void _detach() {
    if (!_listening) return;
    _listening = false;
    session.removeListener(_onSessionChanged);
  }

  void _onSessionChanged() {
    if (session.isSearching) return;
    if (session.matchCount > 0) {
      _detach();
      return;
    }
    _attempt++;
    if (_attempt < _patterns.length) {
      session.search(
        _patterns[_attempt],
        immediately: true,
        startPageNumber: _startPage,
        goToFirstMatch: _startPage == null,
      );
    } else {
      _detach();
    }
  }
}
