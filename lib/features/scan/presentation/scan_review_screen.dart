import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/scan/scan_pdf.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/upload/upload_file.dart';
import '../../../core/widgets/app_bottom_actions.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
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
    final name = AppLocalizations.of(context).scanFileName(stamp);
    final file = UploadFile.fromBytes(pdf, name: '$name.pdf');
    final entry = ref.read(uploadEntryProvider);
    _pages.clear();
    context.pop();
    entry.open([file]);
  }

  Future<void> _confirmDiscard() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showAppConfirmDialog(
      context,
      title: l10n.scanDiscardTitle,
      body: l10n.scanDiscardBody,
      confirmLabel: l10n.scanDiscard,
    );
    if (discard && mounted) {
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
                        padding: listPagePadding.copyWith(
                          top: AppSpacingTokens.sm,
                        ),
                        itemCount: pages.length,
                        onReorderItem: _pages.move,
                        itemBuilder: (context, index) => _PageRow(
                          key: ValueKey(pages[index].id),
                          page: pages[index],
                          index: index,
                          count: pages.length,
                          onAction: (action) => _onAction(index, action),
                        ),
                      ),
              ),
              AppBottomActions(
                children: [
                  AppButton(
                    label: l10n.scanAddPages,
                    icon: Icons.add_a_photo_outlined,
                    style: AppButtonStyle.tonal,
                    onPressed: _building ? null : _addPages,
                  ),
                  if (pages.isNotEmpty)
                    AppButton(
                      key: const Key('scan-continue'),
                      label: l10n.scanContinue(pages.length),
                      icon: Icons.picture_as_pdf_outlined,
                      onPressed: _building ? null : _continue,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One page, on its own segment of the list: its image, its number and
/// what can be done with it.
class _PageRow extends StatelessWidget {
  const _PageRow({
    super.key,
    required this.page,
    required this.index,
    required this.count,
    required this.onAction,
  });

  final ScanPage page;
  final int index;
  final int count;
  final ValueChanged<_PageAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = index + 1;
    final isLast = index == count - 1;
    return appListSegment(
      index: index,
      count: count,
      child: AppListItem(
        leading: AppThumbnail.large(bytes: page.image),
        title: l10n.scanPage(number),
        trailing: AppActionMenuButton<_PageAction>(
          tooltip: l10n.scanPageOptions(number),
          onSelected: onAction,
          options: [
            if (index > 0)
              AppMenuOption(
                value: _PageAction.moveUp,
                label: l10n.scanMoveUp,
                icon: Icons.arrow_upward,
              ),
            if (!isLast)
              AppMenuOption(
                value: _PageAction.moveDown,
                label: l10n.scanMoveDown,
                icon: Icons.arrow_downward,
              ),
            AppMenuOption(
              value: _PageAction.retake,
              label: l10n.scanRetake,
              icon: Icons.photo_camera_outlined,
            ),
            AppMenuOption(
              value: _PageAction.delete,
              label: l10n.scanDelete,
              icon: Icons.delete_outline,
            ),
          ],
        ),
      ),
    );
  }
}
