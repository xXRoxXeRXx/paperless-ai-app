import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_passage.dart';
import 'document_pdf_passage.dart';
import 'document_pdf_search_bar.dart';

/// Gives the PDF viewer's own text, such as what screen readers announce
/// for a page, in the app's language.
final pdfViewerLocalizationsDelegate = PdfrxLocalizations.delegate(
  _pdfViewerStrings,
);

PdfrxLocalizations _pdfViewerStrings(Locale locale) =>
    _PdfViewerStrings(lookupAppLocalizations(locale));

class _PdfViewerStrings extends PdfrxLocalizations {
  const _PdfViewerStrings(this.l10n);

  final AppLocalizations l10n;

  @override
  String pageLabel(int pageNumber) => l10n.detailPdfPageLabel(pageNumber);
}

/// A PDF in memory: pinch or double-tap to zoom, scroll through the pages,
/// search text with match highlighting, jump to a Chat Source passage, and
/// step page by page with the bar at the bottom.
class DocumentPdfView extends StatefulWidget {
  const DocumentPdfView({
    super.key,
    required this.sourceName,
    required this.bytes,
    this.passage,
    this.searchOpen = false,
    this.onCloseSearch,
  });

  /// Identifies the document to the PDF engine's cache.
  final String sourceName;
  final Uint8List bytes;

  /// Optional Chat Source passage to jump to and highlight once loaded.
  final DocumentPassage? passage;

  /// Whether the in-document search bar is shown over the PDF.
  final bool searchOpen;

  /// Called when the user closes the search bar.
  final VoidCallback? onCloseSearch;

  @override
  State<DocumentPdfView> createState() => _DocumentPdfViewState();
}

class _DocumentPdfViewState extends State<DocumentPdfView> {
  final _controller = PdfViewerController();
  late final PdfrxSearchSession _searchSession;
  late final PdfPassageNavigator _passageNavigator;
  int? _pageCount;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _searchSession = PdfrxSearchSession(_controller, currentPage: () => _page);
    _passageNavigator = PdfPassageNavigator(
      session: _searchSession,
      goToPage: _goTo,
    );
  }

  @override
  void didUpdateWidget(DocumentPdfView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.searchOpen && widget.searchOpen) {
      _passageNavigator.cancel();
    } else if (oldWidget.searchOpen && !widget.searchOpen) {
      _searchSession.reset();
    }
    if (oldWidget.passage != widget.passage &&
        widget.passage != null &&
        _pageCount != null) {
      _passageNavigator.apply(widget.passage!, pageCount: _pageCount!);
    }
  }

  @override
  void dispose() {
    _passageNavigator.cancel();
    _searchSession.dispose();
    super.dispose();
  }

  void _goTo(int page) => _controller.goToPage(pageNumber: page);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final count = _pageCount;
    return Stack(
      children: [
        Localizations.override(
          context: context,
          delegates: [pdfViewerLocalizationsDelegate],
          child: PdfViewer.data(
            widget.bytes,
            sourceName: widget.sourceName,
            controller: _controller,
            params: PdfViewerParams(
              // The pages fill the body edge to edge on this role, not the
              // engine's grey.
              backgroundColor: colors.surfaceContainer,
              // Flat, as Material 3 surfaces are: no shadow around a page.
              pageDropShadow: null,
              matchTextColor: colors.secondary.withValues(
                alpha: AppOpacityTokens.pdfSearchMatch,
              ),
              activeMatchTextColor: colors.primary.withValues(
                alpha: AppOpacityTokens.pdfSearchActiveMatch,
              ),
              pagePaintCallbacks: [_searchSession.pageTextMatchPaintCallback],
              onViewerReady: (document, controller) {
                if (!mounted) return;
                final pages = document.pages.length;
                setState(() {
                  _pageCount = pages;
                  _page = controller.pageNumber ?? 1;
                });
                final passage = widget.passage;
                if (passage != null) {
                  _passageNavigator.apply(passage, pageCount: pages);
                }
              },
              onPageChanged: (page) {
                if (page != null && mounted) setState(() => _page = page);
              },
            ),
          ),
        ),
        if (widget.searchOpen)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DocumentPdfSearchBar(
              session: _searchSession,
              onClose: widget.onCloseSearch ?? () {},
            ),
          ),
        if (count != null && count > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: AppSpacingTokens.md,
            child: Center(
              // A flat pill on its own surface, like the search bar.
              child: Material(
                key: const ValueKey('pdf-page-bar'),
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                shape: const StadiumBorder(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      tooltip: l10n.detailPreviousPage,
                      icon: Icons.chevron_left,
                      onPressed: _page > 1 ? () => _goTo(_page - 1) : null,
                    ),
                    Text(l10n.detailPageOf(_page, count)),
                    AppIconButton(
                      tooltip: l10n.detailNextPage,
                      icon: Icons.chevron_right,
                      onPressed: _page < count ? () => _goTo(_page + 1) : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
