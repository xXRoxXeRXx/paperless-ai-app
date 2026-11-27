import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A short list in the Material 3 segmented style: each item on a surface
/// of its own, a hairline gap apart, the group rounded at its outer ends.
/// The items are usually [AppListItem]s.
class AppSegmentedList extends StatelessWidget {
  const AppSegmentedList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final last = children.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacingTokens.xxs,
      children: [
        for (final (index, child) in children.indexed)
          AppListSegment(first: index == 0, last: index == last, child: child),
      ],
    );
  }
}

/// One item's surface in an [AppSegmentedList]: large corners where it
/// ends the group, small ones where it meets its neighbours.
class AppListSegment extends StatelessWidget {
  const AppListSegment({
    super.key,
    this.first = true,
    this.last = true,
    required this.child,
  });

  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const outer = Radius.circular(AppShapeTokens.medium);
    const inner = Radius.circular(AppShapeTokens.extraSmall);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: first ? outer : inner,
          bottom: last ? outer : inner,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
