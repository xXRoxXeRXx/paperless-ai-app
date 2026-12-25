import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/credentials/account.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_delete.dart';

/// Asks the user to confirm deleting [count] Documents. A single Document
/// is named by its [title] when known. Says that they move to the Trash
/// and can be restored when the Instance has one (see
/// [Capabilities.deleteMovesToTrash]), otherwise that they are deleted
/// for good. True when the user confirmed.
Future<bool> confirmDocumentDelete(
  BuildContext context,
  WidgetRef ref, {
  int count = 1,
  String? title,
}) {
  final l10n = AppLocalizations.of(context);
  final single = count == 1;
  final name = title ?? l10n.documentsTitle;
  final toTrash =
      ref.read(capabilitiesProvider).current?.deleteMovesToTrash ?? false;
  return showAppConfirmDialog(
    context,
    icon: Icons.delete_outline,
    title: single
        ? l10n.detailDeleteConfirmTitle
        : l10n.documentsDeleteManyConfirmTitle(count),
    body: switch ((single, toTrash)) {
      (true, true) => l10n.detailDeleteToTrashConfirmBody(name),
      (true, false) => l10n.detailDeleteConfirmBody(name),
      (false, true) => l10n.documentsDeleteManyToTrashConfirmBody(count),
      (false, false) => l10n.documentsDeleteManyConfirmBody(count),
    },
    confirmLabel: l10n.detailDelete,
  );
}

/// What to tell the user after deleting one Document; null when there is
/// nothing to tell here.
String? documentDeleteMessage(
  AppLocalizations l10n,
  DocumentDeleteOutcome outcome,
) => switch (outcome) {
  DocumentDeleted() => l10n.detailDeleted,
  DocumentDeleteFailed(:final error) => l10n.detailDeleteFailed(
    errorText(l10n, error),
  ),
  DocumentDeleteCutOff() => null,
};

/// What to tell the user about a delete in [account] that was cut off,
/// before every Document was deleted, by leaving that Account.
String cutOffDeleteMessage(
  AppLocalizations l10n,
  BatchDeleteResult result,
  Account account,
) {
  // As on the Accounts screen.
  final name = account.userName ?? l10n.connectionInstance;
  if (result.total == 1) return l10n.detailDeleteCutOff(name);
  final deleted = result.deleted.length;
  return result.unknown.isEmpty
      ? l10n.documentsDeleteCutOff(name, deleted, result.total)
      : l10n.documentsDeleteCutOffUnknown(name, deleted, result.total);
}

/// What to tell the user after deleting several Documents at once.
String batchDeleteMessage(AppLocalizations l10n, BatchDeleteResult result) {
  if (result.allSucceeded) {
    return result.deleted.length == 1
        ? l10n.detailDeleted
        : l10n.documentsDeletedMany(result.deleted.length);
  }
  if (result.noneSucceeded) {
    return result.total == 1 && result.lastError != null
        ? l10n.detailDeleteFailed(errorText(l10n, result.lastError))
        : l10n.documentsDeleteAllFailed;
  }
  return l10n.documentsDeletePartialFailure(
    result.deleted.length,
    result.total,
    result.failed.length,
  );
}
