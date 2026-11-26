import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/scan/scan_pdf.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_thumbnail.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../upload/presentation/upload_entry.dart';
import 'scan_capture.dart';
import 'scan_controller.dart';

/// The review of a scan: reorder, delete and retake pages, add more, then
/// combine them into one PDF and hand it to the upload form.
class ScanReviewScreen extends ConsumerStatefulWidget {
  const ScanReviewScreen({super.key});

  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

enum _PageAction { moveUp, moveDown, retake, delete }

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  bool _building = false;

  ScanController get _pages => ref.read(scanControllerProvider.notifier);

  Future<void> _addPages() async {
    final images = await captureScan(context, ref);
    if (images.isNotEmpty) _pages.add(images);
  }

  Future<void> _retake(int index) async {
    final images = await captureScan(context, ref, singlePage: true);
    if (images.isNotEmpty) _pages.replace(index, images.first);
  }

  void _onAction(int index, _PageAction action) => switch (action) {
    _PageAction.moveUp => _pages.move(index, index - 1),
    _PageAction.moveDown => _pages.move(index, index + 1),
    _PageAction.retake => _retake(index),
    _PageAction.delete => _pages.remove(index),
  };

  /// Combines the pages into one PDF and opens the upload form with it.
  Future<void> _continue() async {
    setState(() => _building = true);
    final pages = ref.read(scanControllerProvider);
    final pdf = await scanPdf([for (final page in pages) page.image]);
    if (!mounted) return;
    final stamp = DateFormat('yyyy-MM-dd HHmm').format(DateTime.now());
    final file = UploadFile.fromBytes(pdf, name: 'Scan $stamp.pdf');
    final entry = ref.read(uploadEntryProvider);
    _pages.clear();
    context.pop();
    entry.open([file]);
  }

  Future<void> _confirmDiscard() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.scanDiscardTitle),
        content: Text(l10n.scanDiscardBody),
        actions: [
          AppButton(
            label: l10n.cancel,
            style: AppButtonStyle.text,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            label: l10n.scanDiscard,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if ((discard ?? false) && mounted) {
      _pages.clear();
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = ref.watch(scanControllerProvider);
    return PopScope(
      // Scanned pages exist only here: ask before throwing them away.
      canPop: pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.scanReviewTitle)),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: pages.isEmpty
                    ? AppStateView(
                        icon: Icons.document_scanner_outlined,
                        title: l10n.scanNoPages,
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.all(AppSpacingTokens.lg),
                        itemCount: pages.length,
                        onReorderItem: _pages.move,
                        itemBuilder: (context, index) => _PageCard(
                          key: ValueKey(pages[index].id),
                          page: pages[index],
                          index: index,
                          isLast: index == pages.length - 1,
                          onAction: (action) => _onAction(index, action),
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacingTokens.lg,
                  AppSpacingTokens.sm,
                  AppSpacingTokens.lg,
                  AppSpacingTokens.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppButton(
                      label: l10n.scanAddPages,
                      icon: Icons.add_a_photo_outlined,
                      style: AppButtonStyle.outlined,
                      onPressed: _building ? null : _addPages,
                    ),
                    if (pages.isNotEmpty) ...[
                      const SizedBox(height: AppSpacingTokens.sm),
                      AppButton(
                        key: const Key('scan-continue'),
                        label: l10n.scanContinue(pages.length),
                        icon: Icons.picture_as_pdf_outlined,
                        onPressed: _building ? null : _continue,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One page: its image, its number and what can be done with it.
class _PageCard extends StatelessWidget {
  const _PageCard({
    super.key,
    required this.page,
    required this.index,
    required this.isLast,
    required this.onAction,
  });

  final ScanPage page;
  final int index;
  final bool isLast;
  final ValueChanged<_PageAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = index + 1;
    return AppCard(
      padded: false,
      child: AppListItem(
        leading: AppThumbnail(bytes: page.image, width: 72, height: 96),
        title: l10n.scanPage(number),
        trailing: PopupMenuButton<_PageAction>(
          tooltip: l10n.scanPageOptions(number),
          onSelected: onAction,
          itemBuilder: (context) => [
            if (index > 0)
              PopupMenuItem(
                value: _PageAction.moveUp,
                child: Text(l10n.scanMoveUp),
              ),
            if (!isLast)
              PopupMenuItem(
                value: _PageAction.moveDown,
                child: Text(l10n.scanMoveDown),
              ),
            PopupMenuItem(
              value: _PageAction.retake,
              child: Text(l10n.scanRetake),
            ),
            PopupMenuItem(
              value: _PageAction.delete,
              child: Text(l10n.scanDelete),
            ),
          ],
        ),
      ),
    );
  }
}
