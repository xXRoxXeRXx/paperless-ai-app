import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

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
    this.monospaceSubtitle = false,
    this.singleLine = false,
    this.overline,
    this.trailingText,
    this.titleMaxLines,
    this.subtitleMaxLines,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;

  /// Null uses the theme's icon color.
  final Color? leadingIconColor;

  /// A leading widget such as a thumbnail; replaces [leadingIcon].
  final Widget? leading;

  /// Makes this a Material 3 three-line item: a two-line [subtitle] gets
  /// room, and the item is at least the three-line height.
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

  /// Sets the [subtitle] in Geist Mono, for technical values such as an
  /// Instance URL or a version number.
  final bool monospaceSubtitle;

  /// Keeps the [title] and the [subtitle] to one line each, ending in an
  /// ellipsis where they do not fit, as in a Material 3 two-line list
  /// item.
  final bool singleLine;

  /// A short label above the [title], as in a Material 3 three-line list
  /// item, such as a Document's correspondent.
  final String? overline;

  /// Short supporting text at the trailing edge, such as a date; replaces
  /// [trailingIcon] and [trailing].
  final String? trailingText;

  /// Cuts the [title] off after this many lines with an ellipsis; null
  /// follows [singleLine].
  final int? titleMaxLines;

  /// Cuts the [subtitle] off after this many lines with an ellipsis; null
  /// follows [singleLine].
  final int? subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final titleLines = titleMaxLines ?? (singleLine ? 1 : null);
    final subtitleLines = subtitleMaxLines ?? (singleLine ? 1 : null);
    final subtitleText = subtitle == null
        ? null
        : Text(
            subtitle!,
            maxLines: subtitleLines,
            overflow: subtitleLines == null ? null : TextOverflow.ellipsis,
            style: monospaceSubtitle
                ? const TextStyle(fontFamily: AppTypeTokens.monospaceFamily)
                : null,
          );
    final titleText = Text(
      title,
      maxLines: titleLines,
      overflow: titleLines == null ? null : TextOverflow.ellipsis,
    );
    final threeLine = (isThreeLine && subtitle != null) || below != null;
    return ListTile(
      enabled: enabled,
      selected: selected,
      contentPadding: inset ? null : EdgeInsets.zero,
      isThreeLine: threeLine,
      // A three-line item keeps its height when a row lacks the third
      // line.
      minTileHeight: isThreeLine ? AppSizeTokens.threeLineListItem : null,
      leading:
          leading ??
          (leadingIcon == null
              ? null
              : Icon(leadingIcon, color: leadingIconColor)),
      title: overline == null
          ? titleText
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  overline!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle,
                ),
                titleText,
              ],
            ),
      subtitle: below == null
          ? subtitleText
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [?subtitleText, below!],
            ),
      trailing: trailingText != null
          ? Text(trailingText!, style: labelStyle)
          : trailing ?? (trailingIcon == null ? null : Icon(trailingIcon)),
      onTap: onTap,
    );
  }
}
