import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_text_placeholder.dart';
import 'app_tonal_icon.dart';

/// What sits at the start of an [AppListItem].
sealed class AppListLeading {
  const AppListLeading();

  /// A plain Material icon; screen readers read [semanticLabel] where the
  /// icon says something the row's text does not.
  const factory AppListLeading.icon(IconData icon, {String? semanticLabel}) =
      AppListLeadingIcon;

  /// An icon inside a filled tonal circle ([AppTonalIcon]), as in Android's
  /// Settings app.
  const factory AppListLeading.tonalIcon(
    IconData icon, {
    required AppIconTone tone,
  }) = AppListLeadingTonalIcon;

  /// An arbitrary leading widget, such as a thumbnail or avatar.
  const factory AppListLeading.widget(Widget child) = AppListLeadingWidget;
}

/// Plain leading icon for [AppListItem].
final class AppListLeadingIcon extends AppListLeading {
  const AppListLeadingIcon(this.icon, {this.semanticLabel});

  final IconData icon;
  final String? semanticLabel;
}

/// Tonal-circle leading icon for [AppListItem].
final class AppListLeadingTonalIcon extends AppListLeading {
  const AppListLeadingTonalIcon(this.icon, {required this.tone});

  final IconData icon;
  final AppIconTone tone;
}

/// Arbitrary leading widget for [AppListItem].
final class AppListLeadingWidget extends AppListLeading {
  const AppListLeadingWidget(this.child);

  final Widget child;
}

/// What sits at the end of an [AppListItem].
sealed class AppListTrailing {
  const AppListTrailing();

  /// A plain Material icon, such as a chevron or external-link arrow.
  const factory AppListTrailing.icon(IconData icon) = AppListTrailingIcon;

  /// Short supporting text at the end of the first line (the overline, or
  /// else the title), such as a date. The lines below keep the full width.
  /// [highlighted] sets it bold in `primary`, for the one row of a list that
  /// comes next.
  const factory AppListTrailing.text(String text, {bool highlighted}) =
      AppListTrailingText;

  /// An arbitrary trailing widget, such as an action button.
  const factory AppListTrailing.widget(Widget child) = AppListTrailingWidget;
}

/// Plain trailing icon for [AppListItem].
final class AppListTrailingIcon extends AppListTrailing {
  const AppListTrailingIcon(this.icon);

  final IconData icon;
}

/// First-line trailing text for [AppListItem].
final class AppListTrailingText extends AppListTrailing {
  const AppListTrailingText(this.text, {this.highlighted = false});

  final String text;
  final bool highlighted;
}

/// Arbitrary trailing widget for [AppListItem].
final class AppListTrailingWidget extends AppListTrailing {
  const AppListTrailingWidget(this.child);

  final Widget child;
}

/// One row of a list. Feature code uses this wrapper, never Material's
/// [ListTile] directly.
class AppListItem extends StatelessWidget {
  const AppListItem({
    super.key,
    required this.title,
    this.overline,
    this.overlinePending = false,
    this.subtitle,
    this.subtitlePending = false,
    this.below,
    this.leading,
    this.trailing,
    this.action,
    this.isThreeLine = false,
    this.titleMaxLines,
    this.subtitleMaxLines,
    this.monospaceSubtitle = false,
    this.enabled = true,
    this.selected = false,
    this.focusNode,
    this.onTap,
    this.onLongPress,
  });

  final String title;

  /// A short label above the [title], as in a Material 3 three-line list
  /// item, such as a Document's correspondent.
  final String? overline;

  /// Shows an [AppTextPlaceholder] in place of the [overline] while it is
  /// still loading.
  final bool overlinePending;
  final String? subtitle;

  /// Shows an [AppTextPlaceholder] in place of the [subtitle] while it is
  /// still loading; it counts as a subtitle for [isThreeLine].
  final bool subtitlePending;

  /// Extra content under the [subtitle], such as a search snippet.
  final Widget? below;

  /// Leading icon, tonal icon, or custom widget.
  final AppListLeading? leading;

  /// Trailing icon, first-line text, or custom widget.
  final AppListTrailing? trailing;

  /// A button at the trailing edge, such as an `AppIconButton` for one
  /// action on the row. It may go with trailing text, which stays at the
  /// end of the first line; not with a trailing icon or widget.
  final Widget? action;

  /// Makes this a Material 3 three-line item: a two-line [subtitle] gets
  /// room, and the item is at least the three-line height.
  final bool isThreeLine;

  /// Cuts the [title] off after this many lines with an ellipsis.
  final int? titleMaxLines;

  /// Cuts the [subtitle] off after this many lines with an ellipsis.
  final int? subtitleMaxLines;

  /// Sets the [subtitle] in Roboto Mono, for technical values such as an
  /// Instance URL or a version number.
  final bool monospaceSubtitle;
  final bool enabled;

  /// Marks the item as selected, such as the Document shown beside the
  /// list or one picked in multi-select: the Material 3 selected list item
  /// (`AppListTokens`), on `secondaryContainer` with rounded corners and
  /// every text in `onSecondaryContainer` (set in the list tile theme).
  final bool selected;
  final FocusNode? focusNode;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    assert(
      action == null || trailing == null || trailing is AppListTrailingText,
      'An action goes only with trailing text.',
    );
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: selected
          ? theme.colorScheme.onSecondaryContainer
          : theme.colorScheme.onSurfaceVariant,
    );
    final subtitleText = subtitlePending
        ? const AppTextPlaceholder(widthFactor: 0.6)
        : subtitle == null
        ? null
        : Text(
            subtitle!,
            maxLines: subtitleMaxLines,
            overflow: subtitleMaxLines == null ? null : TextOverflow.ellipsis,
            style: monospaceSubtitle
                ? const TextStyle(fontFamily: AppTypeTokens.monospaceFamily)
                : null,
          );
    final titleText = Text(
      title,
      maxLines: titleMaxLines,
      overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
    );
    final threeLine =
        (isThreeLine && (subtitle != null || subtitlePending)) || below != null;
    final overlineText = overlinePending
        ? AppTextPlaceholder(style: labelStyle, widthFactor: 0.4)
        : overline == null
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
    if (trailing case AppListTrailingText(:final text, :final highlighted)) {
      firstLine = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: firstLine),
          const SizedBox(width: AppSpacingTokens.sm),
          Text(
            text,
            style: highlighted
                ? labelStyle?.copyWith(
                    color: selected ? null : theme.colorScheme.primary,
                    fontWeight: AppTypeTokens.strongEmphasis,
                  )
                : labelStyle,
          ),
        ],
      );
    }
    return ListTile(
      enabled: enabled,
      selected: selected,
      focusNode: focusNode,
      isThreeLine: threeLine,
      // Leading and trailing elements sit centred, also beside three lines.
      titleAlignment: ListTileTitleAlignment.center,
      // A three-line item keeps its height when a row lacks the third
      // line.
      minTileHeight: isThreeLine ? AppSizeTokens.threeLineListItem : null,
      leading: switch (leading) {
        null => null,
        AppListLeadingIcon(:final icon, :final semanticLabel) => Icon(
          icon,
          semanticLabel: semanticLabel,
        ),
        AppListLeadingTonalIcon(:final icon, :final tone) => AppTonalIcon(
          icon,
          tone: tone,
        ),
        AppListLeadingWidget(:final child) => child,
      },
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
      trailing: switch (trailing) {
        null || AppListTrailingText() => action,
        AppListTrailingIcon(:final icon) => Icon(icon),
        AppListTrailingWidget(:final child) => child,
      },
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
