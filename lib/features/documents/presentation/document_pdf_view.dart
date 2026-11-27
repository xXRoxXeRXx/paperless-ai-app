import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// A PDF in memory: pinch or double-tap to zoom, scroll through the pages,
/// and step page by page with the bar at the bottom.
class DocumentPdfView extends StatefulWidget {
  const DocumentPdfView({
    super.key,
    required this.sourceName,
    required this.bytes,
  });

  /// Identifies the document to the PDF engine's cache.
  final String sourceName;
  final Uint8List bytes;

  @override
  State<DocumentPdfView> createState() => _DocumentPdfViewState();
}

class _DocumentPdfViewState extends State<DocumentPdfView> {
  final _controller = PdfViewerController();
  int? _pageCount;
  int _page = 1;

  void _goTo(int page) => _controller.goToPage(pageNumber: page);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final count = _pageCount;
    return Stack(
      children: [
        PdfViewer.data(
          widget.bytes,
          sourceName: widget.sourceName,
          controller: _controller,
          params: PdfViewerParams(
            // The pages fill the body edge to edge on this role, not the
            // engine's grey.
            backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
            // Flat, as Material 3 surfaces are: no shadow around a page.
            pageDropShadow: null,
            onViewerReady: (document, controller) {
              if (!mounted) return;
              setState(() {
                _pageCount = document.pages.length;
                _page = controller.pageNumber ?? 1;
              });
            },
            onPageChanged: (page) {
              if (page != null && mounted) setState(() => _page = page);
            },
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
