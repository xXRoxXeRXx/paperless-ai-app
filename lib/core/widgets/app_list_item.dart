import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_tonal_icon.dart';

/// One row of a list. Feature code uses this wrapper, never Material's
/// [ListTile] directly.
class AppListItem extends StatelessWidget {
  const AppListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.leadingIconColor,
    this.leadingIconTone,
    this.leading,
    this.isThreeLine = false,
    this.below,
    this.trailingIcon,
    this.trailing,
    this.onTap,
    this.onLongPress,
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

  /// Sets the [leadingIcon] in a filled circle of this tone, as in
  /// Android's Settings app; replaces [leadingIconColor].
  final AppIconTone? leadingIconTone;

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
  final VoidCallback? onLongPress;
  final bool enabled;

  /// Marks the item as selected, such as the Document shown beside the
  /// list or one picked in multi-select: the Material 3 selected list item
  /// (`AppListTokens`), on `secondaryContainer` with rounded corners and
  /// every text in `onSecondaryContainer` (set in the list tile theme).
  final bool selected;

  /// False removes the horizontal padding, so the item lines up with other
  /// content of the screen instead of the edges of a card.
  final bool inset;

  /// Sets the [subtitle] in Roboto Mono, for technical values such as an
  /// Instance URL or a version number.
  final bool monospaceSubtitle;

  /// Keeps the [title] and the [subtitle] to one line each, ending in an
  /// ellipsis where they do not fit, as in a Material 3 two-line list
  /// item.
  final bool singleLine;

  /// A short label above the [title], as in a Material 3 three-line list
  /// item, such as a Document's correspondent.
  final String? overline;

  /// Short supporting text at the end of the first line (the [overline],
  /// or else the [title]), such as a date. The lines below keep the full
  /// width.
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
      color: selected
          ? theme.colorScheme.onSecondaryContainer
          : theme.colorScheme.onSurfaceVariant,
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
    final overlineText = overline == null
        ? null
        : Text(
            overline!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: labelStyle,
          );
    // The trailing text sits at the end of the first line only, like the
    // date in a mail inbox, so the lines below run to the edge.
    Widget firstLine = overlineText ?? titleText;
    if (trailingText case final text?) {
      firstLine = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: firstLine),
          const SizedBox(width: AppSpacingTokens.sm),
          Text(text, style: labelStyle),
        ],
      );
    }
    return ListTile(
      enabled: enabled,
      selected: selected,
      shape: selected
          ? const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(
                Radius.circular(AppListTokens.selectedItemRadius),
              ),
            )
          : null,
      contentPadding: inset ? null : EdgeInsets.zero,
      isThreeLine: threeLine,
      // Leading and trailing elements sit centred, also beside three lines.
      titleAlignment: ListTileTitleAlignment.center,
      // A three-line item keeps its height when a row lacks the third
      // line.
      minTileHeight: isThreeLine ? AppSizeTokens.threeLineListItem : null,
      leading:
          leading ??
          leadingIconWidget(leadingIcon, leadingIconTone, leadingIconColor),
      title: overlineText == null
          ? firstLine
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [firstLine, titleText],
            ),
      subtitle: below == null
          ? subtitleText
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [?subtitleText, below!],
            ),
      trailing: trailing ?? (trailingIcon == null ? null : Icon(trailingIcon)),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// The leading element for a row's [icon]: in a tonal circle when [tone]
/// is set, else a plain icon in [color]. Shared by the list row wrappers.
Widget? leadingIconWidget(IconData? icon, AppIconTone? tone, [Color? color]) {
  if (icon == null) return null;
  if (tone != null) return AppTonalIcon(icon, tone: tone);
  return Icon(icon, color: color);
}
