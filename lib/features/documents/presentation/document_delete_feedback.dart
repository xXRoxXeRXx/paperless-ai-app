import 'package:material_ui/material_ui.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_delete.dart';

/// Asks the user to confirm permanently deleting [count] Documents. A
/// single Document is named by its [title] when known. True when the user
/// confirmed.
Future<bool> confirmDocumentDelete(
  BuildContext context, {
  int count = 1,
  String? title,
}) {
  final l10n = AppLocalizations.of(context);
  final single = count == 1;
  return showAppConfirmDialog(
    context,
    icon: Icons.delete_outline,
    title: single
        ? l10n.detailDeleteConfirmTitle
        : l10n.documentsDeleteManyConfirmTitle(count),
    body: single
        ? l10n.detailDeleteConfirmBody(title ?? l10n.documentsTitle)
        : l10n.documentsDeleteManyConfirmBody(count),
    confirmLabel: l10n.detailDelete,
  );
}

/// What to tell the user after deleting one Document.
String documentDeleteMessage(
  AppLocalizations l10n,
  DocumentDeleteOutcome outcome,
) => switch (outcome) {
  DocumentDeleted() => l10n.detailDeleted,
  DocumentDeleteFailed(:final error) => l10n.detailDeleteFailed(
    errorText(l10n, error),
  ),
};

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
