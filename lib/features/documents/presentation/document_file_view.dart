import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_file.dart';
import '../data/document_passage.dart';
import 'document_detail_controller.dart';
import 'document_pdf_view.dart';

/// The file of one Document: PDFs in the PDF viewer, images in a zoomable
/// image viewer, anything else with a way to open it elsewhere.
class DocumentFileView extends ConsumerWidget {
  const DocumentFileView({
    super.key,
    required this.documentId,
    required this.file,
    this.onOpenInOtherApp,
    this.passage,
    this.searchOpen = false,
    this.onCloseSearch,
  });

  final int documentId;
  final AsyncValue<DocumentFile> file;
  final VoidCallback? onOpenInOtherApp;
  final DocumentPassage? passage;
  final bool searchOpen;
  final VoidCallback? onCloseSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final loaded = file.value;
    if (loaded == null) {
      if (file.hasError) {
        return AppStateView.error(
          title: l10n.detailFileLoadFailed,
          message: errorText(l10n, file.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(documentFileProvider(documentId)),
        );
      }
      return const AppStateView.loading();
    }

    Widget cannotShow() => AppStateView(
      icon: Icons.insert_drive_file_outlined,
      title: l10n.detailCannotShowTitle,
      message: l10n.detailCannotShowBody,
      actionLabel: l10n.detailOpenInOtherApp,
      onAction: onOpenInOtherApp,
    );

    if (loaded.isPdf) {
      return DocumentPdfView(
        key: ValueKey('pdf-$documentId'),
        sourceName: 'document-$documentId',
        bytes: loaded.bytes,
        passage: passage,
        searchOpen: searchOpen,
        onCloseSearch: onCloseSearch,
      );
    }
    if (loaded.isImage) {
      return InteractiveViewer(
        key: const ValueKey('document-image-viewer'),
        minScale: 1,
        maxScale: 6,
        child: Center(
          child: Image.memory(
            loaded.bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (context, _, _) => cannotShow(),
          ),
        ),
      );
    }
    return cannotShow();
  }
}
