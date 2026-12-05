import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'pixel_snapped.dart';

/// A short list in the Material 3 segmented style: each item on a surface
/// of its own, a hairline gap apart, the group rounded at its outer ends.
/// The items are usually [AppListItem]s.
///
/// Segments, the gaps between them and so their rows lie on whole
/// physical pixels (see [AppListSegment]).
class AppSegmentedList extends StatelessWidget {
  const AppSegmentedList({
    super.key,
    required this.children,
    this.selectedIndex,
  });

  final List<Widget> children;

  /// Index of the selected row, if any: its segment takes the selected
  /// item's shape and `secondaryContainer` surface so unselected inner
  /// corners never peek out behind it.
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) {
    final last = children.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _segmentGap(context),
      children: [
        for (final (index, child) in children.indexed)
          AppListSegment(
            first: index == 0,
            last: index == last,
            selected: index == selectedIndex,
            child: child,
          ),
      ],
    );
  }
}

/// One item's surface in an [AppSegmentedList]: large corners where it
/// ends the group, small ones where it meets its neighbours, or all large
/// corners on `secondaryContainer` while [selected].
///
/// The surface is laid out on whole physical pixels and moved onto the
/// screen's pixel grid ([PixelSnapped]): at a fractional pixel ratio the
/// 12dp gutter and the 2dp gaps would otherwise put its edges, and the
/// text of its row, between pixels, where they render soft.
class AppListSegment extends StatelessWidget {
  const AppListSegment({
    super.key,
    this.first = true,
    this.last = true,
    this.selected = false,
    required this.child,
  });

  final bool first;
  final bool last;
  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(AppListTokens.containerRadius);
    const inner = Radius.circular(AppListTokens.segmentInnerRadius);
    final colors = Theme.of(context).colorScheme;
    return PixelSnapped(
      alignToPixels: true,
      child: Material(
        color: selected ? colors.secondaryContainer : colors.itemSurface,
        shape: RoundedRectangleBorder(
          borderRadius: selected
              ? const BorderRadius.all(
                  Radius.circular(AppListTokens.selectedItemRadius),
                )
              : BorderRadius.vertical(
                  top: first ? outer : inner,
                  bottom: last ? outer : inner,
                ),
        ),
        clipBehavior: Clip.antiAlias,
        // Grows the surface to whole pixels around a row whose height is
        // not.
        child: PixelSnapped(child: child),
      ),
    );
  }
}

/// Row [index] of a lazily built segmented list of [count] rows, such as
/// a paged list in a `ListView.builder`: the row on its own
/// [AppListSegment], rounded at the list's ends (or all large while
/// [selected]), a hairline gap below.
Widget appListSegment({
  required int index,
  required int count,
  bool selected = false,
  required Widget child,
}) => Builder(
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: _segmentGap(context)),
    child: AppListSegment(
      first: index == 0,
      last: index == count - 1,
      selected: selected,
      child: child,
    ),
  ),
);

/// The hairline gap between segments, 2dp rounded to whole physical
/// pixels, so every gap of a list is the same and no edge drifts between
/// pixels.
double _segmentGap(BuildContext context) => roundToPhysicalPixels(
  AppSpacingTokens.xxs,
  MediaQuery.devicePixelRatioOf(context),
);

/// The side gutter of a page whose content is a list, such as Documents,
/// past chats, Settings or the Overview: narrow, so the segments use most
/// of the width.
const listPagePadding = EdgeInsets.symmetric(horizontal: AppSpacingTokens.smd);
