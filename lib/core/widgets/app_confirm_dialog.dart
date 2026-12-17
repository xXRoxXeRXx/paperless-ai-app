import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'app_button.dart';

/// Asks the user to confirm an action in a Material 3 basic dialog:
/// an optional [icon] (in the theme's `secondary`), [title], [body], and
/// two text buttons, Cancel and [confirmLabel], as Compose `DialogTokens`
/// give them (`ActionLabelTextColor` `primary`). A destructive action
/// says so in its [title] and [confirmLabel], not in colour. True when the
/// user confirmed; false when they cancelled or dismissed the dialog.
/// Feature code uses this, never Material's dialog functions directly.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  IconData? icon,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: icon == null ? null : Icon(icon),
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
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Lets the user choose between [choices] in a Material 3 basic dialog,
/// laid out like [showAppConfirmDialog]: Cancel first, then each choice as
/// a text button, the main one last. The chosen value; null when the user
/// cancelled or dismissed the dialog.
Future<T?> showAppChoiceDialog<T>(
  BuildContext context, {
  required String title,
  required String body,
  required List<(String label, T value)> choices,
  IconData? icon,
}) {
  final l10n = AppLocalizations.of(context);
  return showDialog<T>(
    context: context,
    builder: (context) => AlertDialog(
      icon: icon == null ? null : Icon(icon),
      title: Text(title),
      content: Text(body),
      actions: [
        AppButton(
          label: l10n.cancel,
          style: AppButtonStyle.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        for (final (label, value) in choices)
          AppButton(
            label: label,
            style: AppButtonStyle.text,
            onPressed: () => Navigator.of(context).pop(value),
          ),
      ],
    ),
  );
}
