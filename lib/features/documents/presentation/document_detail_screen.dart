import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/share/share_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_segmented_choice.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_detail_controller.dart';
import 'document_details_view.dart';
import 'document_file_view.dart';

enum _DetailView { file, details }

/// One Document, read-only: the file in an in-app viewer and its
/// metadata, with share, "open in another app" and, when the Capabilities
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
  _DetailView _view = _DetailView.file;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(documentDetailProvider(_id));
    // Watched here so the file loads while the details are shown.
    final file = ref.watch(documentFileProvider(_id));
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
          AppIconButton(
            tooltip: l10n.detailShare,
            icon: Icons.share_outlined,
            onPressed: canHandOver ? () => _handOver(share: true) : null,
          ),
          AppIconButton(
            tooltip: l10n.detailOpenInOtherApp,
            icon: Icons.open_in_new,
            onPressed: canHandOver ? () => _handOver(share: false) : null,
          ),
        ],
      ),
      body: SafeArea(
        child: _isGone(detail.error)
            ? AppStateView(
                icon: Icons.visibility_off_outlined,
                title: l10n.detailNotAvailableTitle,
                message: l10n.detailNotAvailableBody,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacingTokens.md,
                      AppSpacingTokens.sm,
                      AppSpacingTokens.md,
                      AppSpacingTokens.sm,
                    ),
                    child: AppSegmentedChoice<_DetailView>(
                      options: [
                        AppChoiceOption(
                          value: _DetailView.file,
                          label: l10n.detailViewFile,
                          icon: Icons.description_outlined,
                        ),
                        AppChoiceOption(
                          value: _DetailView.details,
                          label: l10n.detailViewDetails,
                          icon: Icons.info_outline,
                        ),
                      ],
                      selected: _view,
                      onChanged: (view) => setState(() => _view = view),
                    ),
                  ),
                  Expanded(
                    child: switch (_view) {
                      _DetailView.file => _FileFrame(
                        child: DocumentFileView(
                          documentId: _id,
                          file: file,
                          onOpenInOtherApp: canHandOver
                              ? () => _handOver(share: false)
                              : null,
                        ),
                      ),
                      _DetailView.details => DocumentDetailsView(
                        documentId: _id,
                        detail: detail,
                        onAskAboutDocument: canChat ? _openChat : null,
                        onShare: canHandOver
                            ? () => _handOver(share: true)
                            : null,
                        onOpenInOtherApp: canHandOver
                            ? () => _handOver(share: false)
                            : null,
                      ),
                    },
                  ),
                ],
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

/// The file preview framed as an Ink card: surface, hairline border and
/// rounded corners, inset from the screen edges.
class _FileFrame extends StatelessWidget {
  const _FileFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    const radius = BorderRadius.all(Radius.circular(AppShapeTokens.large));
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacingTokens.md,
        0,
        AppSpacingTokens.md,
        AppSpacingTokens.md,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          color: ink.surface,
          foregroundDecoration: ShapeDecoration(
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: ink.border,
                width: AppSizeTokens.hairline,
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
