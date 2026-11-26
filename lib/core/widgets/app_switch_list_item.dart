import 'package:material_ui/material_ui.dart';

/// A list row with an on/off switch. Feature code uses this wrapper, never
/// Material's [SwitchListTile] directly.
class AppSwitchListItem extends StatelessWidget {
  const AppSwitchListItem({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.leadingIcon,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    secondary: leadingIcon == null ? null : Icon(leadingIcon),
    value: value,
    onChanged: onChanged,
  );
}
