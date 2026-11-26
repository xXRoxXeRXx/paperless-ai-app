import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The main actions of a screen, stacked full width below its scrolling
/// content so they stay in reach. Feature code uses this instead of
/// padding its own column of buttons.
class AppBottomActions extends StatelessWidget {
  const AppBottomActions({super.key, required this.children});

  /// The actions, usually buttons, top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacingTokens.lg,
      AppSpacingTokens.sm,
      AppSpacingTokens.lg,
      AppSpacingTokens.lg,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacingTokens.sm,
      children: children,
    ),
  );
}
