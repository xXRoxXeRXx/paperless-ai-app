import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../scan/presentation/scan_capture.dart';
import 'add_document_fab.dart';
import 'upload_controller.dart';
import 'upload_entry.dart';
import 'upload_item_row.dart';
import 'upload_library_choice.dart';

/// Upload queue and status screen, opened from the Navigation Rail or from the
/// "View" action on an upload Snackbar.
///
/// Opening the screen checks the Processing Status of pending uploads right
/// away.
class UploadScreen extends ConsumerStatefulWidget {
  const UploadScreen({super.key});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(uploadControllerProvider.notifier).checkStatusNow());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final queue = ref.watch(uploadControllerProvider);
    final canUpload = ref.watch(
      capabilitiesProvider.select(
        (c) => c.current?.upload.isAvailable ?? false,
      ),
    );
    final hasItems = queue.items.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.uploadTitle),
        actions: [
          if (queue.hasCompleted)
            AppButton(
              label: l10n.uploadClearCompleted,
              style: AppButtonStyle.text,
              onPressed: () => unawaited(
                ref.read(uploadControllerProvider.notifier).clearCompleted(),
              ),
            ),
        ],
      ),
      floatingActionButton: canUpload ? const AddDocumentFab() : null,
      body: SafeArea(
        child: hasItems
            ? _UploadsQueueBody(queue: queue)
            : _EmptyUploadsBody(
                child: CapabilitiesStateView(
                  padding: const EdgeInsets.all(AppSpacingTokens.md),
                  builder: (context, caps) {
                    final reason = unavailableReasonText(
                      l10n,
                      caps.upload,
                      missingPermission: l10n.accessUploadMissingPermission,
                    );
                    if (reason != null) {
                      return AppStateView(
                        icon: Icons.block,
                        title: l10n.uploadTitle,
                        message: reason,
                      );
                    }
                    return AppStateView(
                      icon: Icons.cloud_upload_outlined,
                      title: l10n.uploadsEmptyTitle,
                      message: l10n.uploadsEmptyMessage,
                      actionLabel: l10n.addDocumentUpload,
                      actionIcon: Icons.upload_file_outlined,
                      onAction: () => unawaited(
                        ref.read(uploadEntryProvider).pickAndUpload(),
                      ),
                      secondaryActionLabel: l10n.addDocumentScan,
                      secondaryActionIcon: Icons.document_scanner_outlined,
                      onSecondaryAction: () =>
                          unawaited(startScan(context, ref)),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

/// The empty Uploads screen: where new uploads go ([UploadLibraryTargetLine])
/// above [child], so the target can be seen and changed before the first
/// scan or upload.
class _EmptyUploadsBody extends ConsumerWidget {
  const _EmptyUploadsBody({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsTarget = ref.watch(
      capabilitiesProvider.select(
        (c) => c.current?.canChooseUploadLibrary ?? false,
      ),
    );
    if (!showsTarget) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: listPagePadding.copyWith(
            top: AppSpacingTokens.md,
            bottom: 0,
          ),
          child: const UploadLibraryTargetLine(),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _UploadsQueueBody extends ConsumerWidget {
  const _UploadsQueueBody({required this.queue});

  final UploadQueueState queue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(uploadControllerProvider.notifier);
    final activeOrProblem = queue.activeOrProblemItems;
    final completed = queue.completedItems;
    final retryableCount = queue.retryableFailedCount;

    return ListView(
      padding: listPagePadding.copyWith(
        top: AppSpacingTokens.md,
        bottom: AppSizeTokens.fabClearance,
      ),
      children: [
        // Where new uploads go, with at least two Libraries to choose from.
        const UploadLibraryTargetLine(),
        if (activeOrProblem.isNotEmpty) ...[
          Row(
            children: [
              Expanded(child: AppSectionHeading(l10n.uploadsActiveHeading)),
              if (retryableCount > 1)
                AppButton(
                  label: l10n.uploadRetryAll,
                  style: AppButtonStyle.text,
                  onPressed: () => unawaited(controller.retryAllFailed()),
                ),
            ],
          ),
          AppSegmentedList(
            children: [
              for (final item in activeOrProblem)
                UploadItemRow(key: ValueKey(item.id), item: item),
            ],
          ),
        ],
        if (activeOrProblem.isNotEmpty && completed.isNotEmpty)
          const SizedBox(height: AppSpacingTokens.lg),
        if (completed.isNotEmpty) ...[
          AppSectionHeading(l10n.uploadsCompletedHeading),
          AppSegmentedList(
            children: [
              for (final item in completed)
                UploadItemRow(key: ValueKey(item.id), item: item),
            ],
          ),
        ],
      ],
    );
  }
}
