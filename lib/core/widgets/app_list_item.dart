import 'package:material_ui/material_ui.dart';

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
    this.below,
    this.trailingIcon,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.selected = false,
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

  /// Extra content under the [subtitle], such as a search snippet.
  final Widget? below;
  final IconData? trailingIcon;

  /// A trailing widget such as an action button; replaces [trailingIcon].
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  /// Marks the item as the one currently open, such as the Document shown
  /// beside the list.
  final bool selected;

  /// False removes the horizontal padding, so the item lines up with other
  /// content of the screen instead of the edges of a card.
  final bool inset;

  @override
  Widget build(BuildContext context) => ListTile(
    enabled: enabled,
    selected: selected,
    contentPadding: inset ? null : EdgeInsets.zero,
    isThreeLine: isThreeLine || below != null,
    leading:
        leading ??
        (leadingIcon == null
            ? null
            : Icon(leadingIcon, color: leadingIconColor)),
    title: Text(title),
    subtitle: below == null
        ? (subtitle == null ? null : Text(subtitle!))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [?(subtitle == null ? null : Text(subtitle!)), below!],
          ),
    trailing: trailing ?? (trailingIcon == null ? null : Icon(trailingIcon)),
    onTap: onTap,
  );
}
