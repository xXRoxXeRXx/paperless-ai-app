import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Text search state and navigation over an open PDF document.
abstract interface class PdfSearchSession implements Listenable {
  int get matchCount;
  int? get currentIndex;
  bool get isSearching;

  void search(
    Pattern pattern, {
    bool immediately = false,
    int? startPageNumber,
    bool goToFirstMatch = true,
  });
  void reset();
  Future<void> nextMatch();
  Future<void> previousMatch();
  void dispose();
}

/// Adapts [PdfTextSearchSession] from `pdfrx` to [PdfSearchSession].
class PdfrxSearchSession implements PdfSearchSession {
  PdfrxSearchSession(PdfViewerController controller, {this.currentPage})
    : _session = PdfTextSearchSession(controller);

  final PdfTextSearchSession _session;
  final int Function()? currentPage;

  @override
  int get matchCount => _session.matches.length;

  @override
  int? get currentIndex => _session.currentIndex;

  @override
  bool get isSearching => _session.isSearching;

  /// Paint callback for [PdfViewerParams.pagePaintCallbacks] to highlight matches.
  void pageTextMatchPaintCallback(
    ui.Canvas canvas,
    Rect pageRect,
    PdfPage page,
  ) => _session.pageTextMatchPaintCallback(canvas, pageRect, page);

  @override
  void search(
    Pattern pattern, {
    bool immediately = false,
    int? startPageNumber,
    bool goToFirstMatch = true,
  }) {
    if (pattern is String && pattern.isEmpty) {
      _session.resetTextSearch();
      return;
    }
    _session.startTextSearch(
      pattern,
      caseInsensitive: true,
      goToFirstMatch: goToFirstMatch,
      searchImmediately: immediately,
      startPageNumber: startPageNumber ?? currentPage?.call(),
    );
  }

  @override
  void reset() => _session.resetTextSearch();

  @override
  Future<void> nextMatch() async {
    await _session.goToNextMatch();
  }

  @override
  Future<void> previousMatch() async {
    await _session.goToPrevMatch();
  }

  @override
  void addListener(VoidCallback listener) => _session.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _session.removeListener(listener);

  @override
  void dispose() => _session.dispose();
}

/// Floating in-document search bar for a PDF viewer: search input, close
/// button, and (while a query is active) a match counter with previous/next
/// navigation.
class DocumentPdfSearchBar extends StatefulWidget {
  const DocumentPdfSearchBar({
    super.key,
    required this.session,
    required this.onClose,
  });

  final PdfSearchSession session;
  final VoidCallback onClose;

  @override
  State<DocumentPdfSearchBar> createState() => _DocumentPdfSearchBarState();
}

class _DocumentPdfSearchBarState extends State<DocumentPdfSearchBar> {
  final _controller = TextEditingController();
  String _lastQuery = '';
  bool _awaitingResults = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    widget.session.addListener(_onSessionChanged);
  }

  @override
  void didUpdateWidget(DocumentPdfSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (_awaitingResults) {
      _awaitingResults = false;
    }
    if (mounted) setState(() {});
  }

  void _onTextChanged() {
    final query = _controller.text;
    if (query == _lastQuery) return;
    _lastQuery = query;
    if (query.isEmpty) {
      _awaitingResults = false;
      widget.session.reset();
    } else {
      _awaitingResults = true;
      widget.session.search(query);
    }
    setState(() {});
  }

  void _onSubmitted(String query) {
    if (query.isEmpty) return;
    widget.session.search(query, immediately: true);
  }

  void _onCleared() {
    _lastQuery = '';
    _awaitingResults = false;
    widget.session.reset();
    setState(() {});
  }

  void _close() {
    _awaitingResults = false;
    widget.session.reset();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasQuery = _controller.text.isNotEmpty;
    final total = widget.session.matchCount;
    final index = widget.session.currentIndex;
    final searching = widget.session.isSearching;
    final showProgress =
        _awaitingResults ||
        (searching && index == null) ||
        (total > 0 && index == null);
    final canPrev = !showProgress && index != null && index > 0;
    final canNext = !showProgress && index != null && index + 1 < total;
    final label = total > 0 && index != null
        ? l10n.detailSearchMatchOf(index + 1, total)
        : l10n.detailSearchMatchOf(0, 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacingTokens.smd,
        AppSpacingTokens.sm,
        AppSpacingTokens.smd,
        0,
      ),
      child: Column(
        key: const ValueKey('pdf-search-bar'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: _controller,
                  hint: l10n.detailSearchInDocument,
                  clearTooltip: l10n.detailSearchClear,
                  autoFocus: true,
                  onSubmitted: _onSubmitted,
                  onCleared: _onCleared,
                ),
              ),
              const SizedBox(width: AppSpacingTokens.xs),
              AppIconButton.tonal(
                tooltip: l10n.detailSearchClose,
                icon: Icons.close,
                onPressed: _close,
              ),
            ],
          ),
          if (hasQuery)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
              child: Material(
                key: const ValueKey('pdf-search-nav-bar'),
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                shape: const StadiumBorder(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacingTokens.md,
                        right: AppSpacingTokens.xs,
                      ),
                      child: showProgress
                          ? const SizedBox.square(
                              dimension: AppSizeTokens.iconSmall,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                padding: EdgeInsets.zero,
                              ),
                            )
                          : Text(
                              label,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                    ),
                    AppIconButton(
                      tooltip: l10n.detailSearchPreviousMatch,
                      icon: Icons.keyboard_arrow_up,
                      onPressed: canPrev ? widget.session.previousMatch : null,
                    ),
                    AppIconButton(
                      tooltip: l10n.detailSearchNextMatch,
                      icon: Icons.keyboard_arrow_down,
                      onPressed: canNext ? widget.session.nextMatch : null,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
