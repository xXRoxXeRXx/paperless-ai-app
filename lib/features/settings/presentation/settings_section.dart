import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_section_heading.dart';

/// One group of the Settings screen: a [title] and the [children] below
/// it. Every section of [SettingsScreen] is built from this, so they look
/// alike.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSectionHeading(title),
      ...children,
      const SizedBox(height: AppSpacingTokens.sm),
    ],
  );
}
