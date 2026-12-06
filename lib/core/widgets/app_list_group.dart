import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_segmented_list.dart';

/// One group of rows on a screen built from groups, such as Settings or
/// Accounts: an [AppSegmentedList] with space below it to the next group.
/// Groups carry no heading; building every group from this keeps them
/// alike.
class AppListGroup extends StatelessWidget {
  const AppListGroup({super.key, required this.children, this.selectedIndex});

  final List<Widget> children;

  /// See [AppSegmentedList.selectedIndex].
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacingTokens.lg),
    child: AppSegmentedList(selectedIndex: selectedIndex, children: children),
  );
}
