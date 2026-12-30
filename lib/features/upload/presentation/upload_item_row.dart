import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_progress_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'upload_controller.dart';

/// One entry in the Uploads status list: progress while uploading, status or
/// error details, per-item cancel/retry/remove controls, and tap-to-open once
/// a Document id is available. Above the file name, the Library it goes or
/// went to (when the Account has Libraries) and the Watched Folder it came
/// from.
class UploadItemRow extends ConsumerWidget {
  const UploadItemRow({super.key, required this.item});

  final UploadItem item;

  String _statusText(AppLocalizations l10n, {required bool heldForUnmetered}) =>
      switch (item.stage) {
        UploadStage.waiting when heldForUnmetered =>
          l10n.uploadWaitingForUnmetered,
        UploadStage.waiting => l10n.uploadWaiting,
        UploadStage.sending => l10n.uploadSending((_progress! * 100).round()),
        UploadStage.processing => l10n.uploadProcessing,
        UploadStage.stored => l10n.uploadStored,
        UploadStage.processed => l10n.uploadProcessed,
        UploadStage.processingFailed => l10n.uploadProcessingFailed,
        UploadStage.processingSkipped => l10n.uploadProcessingSkipped,
        UploadStage.statusUnknown => l10n.uploadStatusUnknown,
        UploadStage.duplicate => l10n.uploadDuplicate,
        UploadStage.rejected => switch (item.phase) {
          RejectedPhase(:final reason?) => l10n.uploadRejectedReason(reason),
          _ => l10n.uploadRejected,
        },
        UploadStage.failed => switch (item.phase) {
          SendFailedPhase(:final error?) => errorText(l10n, error),
          SendFailedPhase(:final reason?) => l10n.uploadFailedReason(reason),
          _ => l10n.uploadFailed,
        },
        UploadStage.forwarded => l10n.uploadForwarded,
      };

  /// The Library this file goes or went to, when the Account has
  /// Libraries: the one chosen when it was queued, or the Instance's
  /// default Library, also in place of a chosen one no longer available.
  String? _libraryText(AppLocalizations l10n, {required bool hasLibraries}) {
    if (!hasLibraries) return null;
    if (item.sentToDefaultLibrary) {
      return l10n.uploadItemDefaultLibraryFallback(
        item.library?.name ?? l10n.uploadLibraryInstanceDefault,
      );
    }
    return l10n.uploadItemLibrary(
      item.library?.name ?? l10n.uploadLibraryInstanceDefault,
    );
  }

  /// The share sent while sending; null otherwise.
  double? get _progress => switch (item.phase) {
    SendingPhase(:final progress) => progress,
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

  AppListTrailing? _buildTrailing(
    AppLocalizations l10n,
    UploadController controller,
  ) {
    if (item.canCancel) {
      return AppListTrailing.widget(
        AppIconButton(
          icon: Icons.close,
          tooltip: l10n.uploadCancel,
          onPressed: () => unawaited(controller.cancel(item.id)),
        ),
      );
    }
    final removeButton = item.canRemove
        ? AppIconButton(
            icon: Icons.close,
            tooltip: l10n.uploadRemove,
            onPressed: () => unawaited(controller.remove(item.id)),
          )
        : null;
    if (item.canRetry) {
      return AppListTrailing.widget(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              icon: Icons.refresh,
              tooltip: l10n.tryAgain,
              onPressed: () => unawaited(controller.retry(item.id)),
            ),
            ?removeButton,
          ],
        ),
      );
    }
    if (removeButton != null) {
      return AppListTrailing.widget(removeButton);
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(uploadControllerProvider.notifier);
    final canRead = ref.watch(
      capabilitiesProvider.select((c) => c.current?.canRead ?? false),
    );
    final openable = canRead ? item.openableDocumentId : null;
    final hasLibraries = ref.watch(
      capabilitiesProvider.select((c) => c.current?.hasLibraries ?? false),
    );
    final heldForUnmetered = ref.watch(
      uploadControllerProvider.select(
        (s) => s.heldForUnmetered.contains(item.id),
      ),
    );
    final overline = [
      ?_libraryText(l10n, hasLibraries: hasLibraries),
      if (item.origin case final origin?)
        l10n.uploadFromWatchedFolder(origin.folderName),
    ];
    return AppListItem(
      leading: AppListLeading.tonalIcon(
        _icon,
        tone: item.stage.isProblem ? AppIconTone.error : AppIconTone.primary,
      ),
      overline: overline.isEmpty
          ? null
          : overline.reduce(l10n.watchedFolderJoin),
      title: item.fileName,
      subtitle: _statusText(l10n, heldForUnmetered: heldForUnmetered),
      isThreeLine: true,
      onTap: openable == null
          ? null
          : () => context.push(AppRoutes.documentDetail(openable)),
      below: switch (_progress) {
        final progress? => Padding(
          padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
          child: AppProgressBar(value: progress),
        ),
        null => null,
      },
      trailing: _buildTrailing(l10n, controller),
    );
  }
}
