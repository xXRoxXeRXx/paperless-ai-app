import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'upload_controller.dart';

/// One sent file: progress while sending, then its result, a retry when
/// it failed, and the way to the Document once it is ready.
class UploadItemRow extends ConsumerWidget {
  const UploadItemRow({super.key, required this.item});

  final UploadItem item;

  String _statusText(AppLocalizations l10n) => switch (item.stage) {
    UploadStage.waiting => l10n.uploadWaiting,
    UploadStage.sending => l10n.uploadSending((item.progress * 100).round()),
    UploadStage.processing => l10n.uploadProcessing,
    UploadStage.stored => l10n.uploadStored,
    UploadStage.processed => l10n.uploadProcessed,
    UploadStage.processingFailed => l10n.uploadProcessingFailed,
    UploadStage.processingSkipped => l10n.uploadProcessingSkipped,
    UploadStage.statusUnknown => l10n.uploadStatusUnknown,
    UploadStage.duplicate => l10n.uploadDuplicate,
    UploadStage.rejected => switch (item.result) {
      UploadRejected(:final reason?) => l10n.uploadRejectedReason(reason),
      _ => l10n.uploadRejected,
    },
    UploadStage.failed => switch (item.error) {
      final error? => errorText(l10n, error),
      null => l10n.uploadFailed,
    },
    UploadStage.forwarded => l10n.uploadForwarded,
  };

  /// The Document to open: a processed upload, or the one that already
  /// held a duplicate.
  int? get _openableId => switch (item.result) {
    UploadStored(:final documentId) when item.stage == UploadStage.processed =>
      documentId,
    UploadDuplicate(:final documentId) => documentId,
    _ => null,
  };

  IconData get _icon => switch (item.stage) {
    UploadStage.waiting ||
    UploadStage.sending ||
    UploadStage.processing => Icons.hourglass_top,
    UploadStage.processingSkipped => Icons.warning_amber_outlined,
    UploadStage.duplicate => Icons.content_copy_outlined,
    UploadStage.forwarded => Icons.cloud_upload_outlined,
    UploadStage.stored || UploadStage.processed => Icons.check_circle_outline,
    UploadStage.processingFailed ||
    UploadStage.statusUnknown ||
    UploadStage.rejected ||
    UploadStage.failed => Icons.error_outline,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(uploadControllerProvider.notifier);
    final openable = _openableId;
    return AppListItem(
      leading: AppListLeading.tonalIcon(
        _icon,
        tone: item.stage.isProblem ? AppIconTone.error : AppIconTone.primary,
      ),
      title: item.fileName,
      subtitle: _statusText(l10n),
      isThreeLine: true,
      below: item.sending
          ? Padding(
              padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
              child: LinearProgressIndicator(value: item.progress),
            )
          : openable == null
          ? null
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.uploadOpenDocument,
                style: AppButtonStyle.text,
                onPressed: () =>
                    context.push(AppRoutes.documentDetail(openable)),
              ),
            ),
      trailing: item.canRetry
          ? AppListTrailing.widget(
              AppButton(
                label: l10n.tryAgain,
                style: AppButtonStyle.text,
                onPressed: () => controller.retry(item.id),
              ),
            )
          : null,
    );
  }
}
