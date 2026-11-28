import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'app_button.dart';

/// Asks the user to confirm an action: [title], [body], a cancel button
/// and [confirmLabel]. True when the user confirmed; false when they
/// cancelled or dismissed the dialog. Feature code uses this, never
/// Material's dialog functions directly.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  IconData? icon,
  bool destructive = false,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: icon == null
          ? null
          : Icon(
              icon,
              color: destructive ? Theme.of(context).colorScheme.error : null,
            ),
      title: Text(title),
      content: Text(body),
      actions: [
        AppButton(
          label: l10n.cancel,
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: confirmLabel,
          destructive: destructive,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
