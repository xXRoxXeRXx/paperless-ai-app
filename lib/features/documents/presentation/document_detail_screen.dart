import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/share/share_service.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_detail_controller.dart';
import 'document_details_view.dart';
import 'document_file_view.dart';

enum _MenuAction { share, openInOtherApp }

/// One Document, read-only: the file edge to edge in an in-app viewer,
/// its metadata in a sheet from the app bar, with share and "open in
/// another app" in the app bar's overflow menu and, when the Capabilities
/// allow it, a Document Chat about it.
class DocumentDetailScreen extends ConsumerStatefulWidget {
  const DocumentDetailScreen({
    super.key,
    required this.documentId,
    this.besideList = false,
  });

  final int documentId;

  /// Shown beside the Document list on a wide screen, where the list's
  /// own back button leaves both, so this one has none.
  final bool besideList;

  @override
  ConsumerState<DocumentDetailScreen> createState() =>
      _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends ConsumerState<DocumentDetailScreen> {
  bool _handingOver = false;

  int get _id => widget.documentId;

  Future<void> _handOver({required bool share}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final file = ref.read(documentFileProvider(_id)).value;
    if (file == null) return;
    final shared = sharedDocumentFile(
      file: file,
      fallbackName: l10n.detailFallbackFileName('$_id'),
      detail: ref.read(documentDetailProvider(_id)).value,
    );
    final service = ref.read(shareServiceProvider);
    setState(() => _handingOver = true);
    String? message;
    try {
      if (share) {
        await service.share(shared);
      } else if (!await service.openInOtherApp(shared)) {
        message = l10n.detailNoAppToOpen;
      }
    } catch (_) {
      message = l10n.detailHandOverFailed;
    } finally {
      if (mounted) setState(() => _handingOver = false);
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openChat() => context.push(AppRoutes.documentChat(_id));

  void _showDetails() => showAppBottomSheet(
    context,
    initialSize: 0.6,
    builder: (context, scroll) =>
        DocumentDetailsView(documentId: _id, scroll: scroll),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(_id));
    final file = ref.watch(documentFileProvider(_id));
    final gone = _isGone(detail.error);
    final canHandOver = file.hasValue && !_handingOver;
    final canChat =
        ref.watch(capabilitiesProvider).value?.documentChat.isAvailable ??
        false;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.besideList,
        title: Text(
          detail.value?.title ?? l10n.documentsTitle,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (canChat)
            AppIconButton(
              tooltip: l10n.chatAskAboutDocument,
              icon: Icons.forum_outlined,
              onPressed: _openChat,
            ),
          if (!gone)
            AppIconButton(
              tooltip: l10n.detailDetails,
              icon: Icons.info_outline,
              onPressed: _showDetails,
            ),
          AppActionMenuButton<_MenuAction>(
            tooltip: l10n.detailMoreActions,
            enabled: canHandOver,
            options: [
              AppMenuOption(
                value: _MenuAction.share,
                label: l10n.detailShare,
                icon: Icons.share_outlined,
              ),
              AppMenuOption(
                value: _MenuAction.openInOtherApp,
                label: l10n.detailOpenInOtherApp,
                icon: Icons.open_in_new,
              ),
            ],
            onSelected: (action) =>
                _handOver(share: action == _MenuAction.share),
          ),
        ],
      ),
      // Edge to edge below the app bar, clear of the system bars.
      body: SafeArea(
        child: gone
            ? AppStateView(
                icon: Icons.visibility_off_outlined,
                title: l10n.detailNotAvailableTitle,
                message: l10n.detailNotAvailableBody,
              )
            : DocumentFileView(
                documentId: _id,
                file: file,
                onOpenInOtherApp: canHandOver
                    ? () => _handOver(share: false)
                    : null,
              ),
      ),
    );
  }

  /// The Document no longer exists or the API Key may no longer read it,
  /// for example a Source of an older chat answer. Trying again cannot
  /// help, unlike a network failure.
  static bool _isGone(Object? error) =>
      error is NotFoundError || error is ForbiddenError;
}
