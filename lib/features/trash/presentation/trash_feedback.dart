import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'trash_controller.dart';

/// Asks the user to confirm permanently deleting [count] trashed Documents.
/// A single Document is named by its [title] when known.
Future<bool> confirmTrashPurge(
  BuildContext context, {
  int count = 1,
  String? title,
}) {
  final l10n = AppLocalizations.of(context);
  final single = count == 1;
  return showAppConfirmDialog(
    context,
    icon: Icons.delete_forever_outlined,
    title: single
        ? l10n.trashPurgeConfirmTitle
        : l10n.trashPurgeManyConfirmTitle(count),
    body: single
        ? l10n.trashPurgeConfirmBody(title ?? l10n.documentsTitle)
        : l10n.trashPurgeManyConfirmBody(count),
    confirmLabel: l10n.trashDeleteForever,
  );
}

/// Asks the user to confirm permanently deleting all [count] purgeable
/// Documents in Trash.
Future<bool> confirmEmptyTrash(BuildContext context, {required int count}) {
  final l10n = AppLocalizations.of(context);
  return showAppConfirmDialog(
    context,
    icon: Icons.delete_forever_outlined,
    title: l10n.trashEmptyConfirmTitle,
    body: l10n.trashEmptyConfirmBody(count),
    confirmLabel: l10n.trashDeleteForever,
  );
}

/// Snackbar message after restoring one or more trashed Documents.
String? trashRestoreMessage(
  AppLocalizations l10n,
  TrashActionOutcome outcome,
) => _trashActionMessage(
  l10n,
  outcome,
  allSucceeded: l10n.trashRestoredMany,
  allFailed: () => l10n.trashRestoreAllFailed,
  singleFailed: l10n.trashRestoreFailed,
  partialFailure: l10n.trashRestorePartialFailure,
);

/// Snackbar message after permanently deleting one or more trashed Documents.
String? trashPurgeMessage(AppLocalizations l10n, TrashActionOutcome outcome) =>
    _trashActionMessage(
      l10n,
      outcome,
      allSucceeded: l10n.trashPurgedMany,
      allFailed: () => l10n.trashPurgeAllFailed,
      singleFailed: l10n.trashPurgeFailed,
      partialFailure: l10n.trashPurgePartialFailure,
    );

/// Null when there is nothing to tell.
String? _trashActionMessage(
  AppLocalizations l10n,
  TrashActionOutcome outcome, {
  required String Function(int count) allSucceeded,
  required String Function() allFailed,
  required String Function(String reason) singleFailed,
  required String Function(int succeeded, int total, int failed) partialFailure,
}) {
  switch (outcome) {
    case TrashActionCutOff():
      return null;
    case TrashActionFailed(:final error):
      return singleFailed(errorText(l10n, error));
    case TrashActionCompleted(:final result):
      if (result.allSucceeded) return allSucceeded(result.succeeded.length);
      if (result.noneSucceeded) {
        if (result.total == 1 && result.failed.first.error.isNotEmpty) {
          return singleFailed(result.failed.first.error);
        }
        return allFailed();
      }
      return partialFailure(
        result.succeeded.length,
        result.total,
        result.failed.length,
      );
  }
}
