import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_segmented_list.dart';

/// One group of rows on the Settings screen: a segmented list with space
/// below it to the next group. Every section of the Settings screen is
/// built from this, so they look alike; groups carry no heading.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.selectedIndex});

  final List<Widget> children;
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacingTokens.lg),
    child: AppSegmentedList(selectedIndex: selectedIndex, children: children),
  );
}
