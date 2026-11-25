import 'package:flutter/material.dart';

/// One row of a list. Feature code uses this wrapper, never Material's
/// [ListTile] directly.
class AppListItem extends StatelessWidget {
  const AppListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.leadingIconColor,
    this.leading,
    this.isThreeLine = false,
    this.trailingIcon,
    this.onTap,
    this.enabled = true,
    this.inset = true,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;

  /// Null uses the theme's icon color.
  final Color? leadingIconColor;

  /// A leading widget such as a thumbnail; replaces [leadingIcon].
  final Widget? leading;

  /// Gives a two-line [subtitle] room.
  final bool isThreeLine;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final bool enabled;

  /// False removes the horizontal padding, so the item lines up with other
  /// content of the screen instead of the edges of a card.
  final bool inset;

  @override
  Widget build(BuildContext context) => ListTile(
    enabled: enabled,
    contentPadding: inset ? null : EdgeInsets.zero,
    isThreeLine: isThreeLine,
    leading:
        leading ??
        (leadingIcon == null
            ? null
            : Icon(leadingIcon, color: leadingIconColor)),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: trailingIcon == null ? null : Icon(trailingIcon),
    onTap: onTap,
  );
}
