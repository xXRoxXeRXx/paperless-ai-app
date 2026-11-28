import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_bottom_actions.dart';
import 'app_segmented_list.dart';

/// The content of a bottom sheet from `showAppBottomSheet` that holds
/// groups of rows, such as the filter sheets: the [title] as a heading
/// below the sheet's drag handle, the [children] scrolling under it with
/// the list page gutter, and the [actions] pinned below, full width.
///
/// Groups are usually an `AppSectionHeading` followed by
/// [appListSegments]: one list child per row, so long groups are laid
/// out lazily.
class AppSheetLayout extends StatelessWidget {
  const AppSheetLayout({
    super.key,
    required this.title,
    required this.children,
    this.scroll,
    this.actions = const [],
  });

  final String title;
  final List<Widget> children;

  /// The sheet's scroll controller, so dragging the list also drags the
  /// sheet.
  final ScrollController? scroll;

  /// Buttons below the list, top to bottom, such as "Done".
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: listPagePadding,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacingTokens.md,
                ),
                child: Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.headlineSmall),
                ),
              ),
              ...children,
            ],
          ),
        ),
        if (actions.isNotEmpty) AppBottomActions(children: actions),
      ],
    );
  }
}

/// [rows] as one segmented group, each on its own [AppListSegment], for a
/// group inside a scrolling list (see `AppSegmentedList` for a short list
/// on its own). Rows inside segments keep their usual inset.
List<Widget> appListSegments(List<Widget> rows) => [
  for (final (index, row) in rows.indexed)
    appListSegment(index: index, count: rows.length, child: row),
];
