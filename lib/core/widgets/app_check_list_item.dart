import 'package:material_ui/material_ui.dart';

/// A list row with a checkbox, for picking several options. Feature code
/// uses this wrapper, never Material's [CheckboxListTile] directly.
class AppCheckListItem extends StatelessWidget {
  const AppCheckListItem({
    super.key,
    required this.title,
    required this.checked,
    required this.onChanged,
    this.subtitle,
    this.trailingText,
  });

  final String title;

  /// A second line, such as where the option comes from.
  final String? subtitle;
  final bool checked;
  final ValueChanged<bool> onChanged;

  /// Short text at the end, such as a count.
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // One control for the whole row (one tap target, one checkbox for
    // screen readers); the trailing text is Material 3 trailing
    // supporting text (`labelSmall`, `onSurfaceVariant`).
    return CheckboxListTile(
      value: checked,
      onChanged: (value) => onChanged(value ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      secondary: trailingText == null
          ? null
          : Text(
              trailingText!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
    );
  }
}
