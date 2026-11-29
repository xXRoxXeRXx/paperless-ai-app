import 'package:material_ui/material_ui.dart';

import 'app_tonal_icon.dart';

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
    this.leadingIconTone,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;

  /// Sets the [leadingIcon] in a filled circle of this tone.
  final AppIconTone? leadingIconTone;
  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    secondary: switch ((leadingIcon, leadingIconTone)) {
      (final icon?, final tone?) => AppTonalIcon(icon, tone: tone),
      (final icon?, null) => Icon(icon),
      _ => null,
    },
    value: value,
    onChanged: onChanged,
  );
}
