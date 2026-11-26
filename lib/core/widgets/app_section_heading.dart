import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Title above a group of content on a screen, with the space to the
/// group before it. Feature code uses this instead of styling a [Text].
class AppSectionHeading extends StatelessWidget {
  const AppSectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(
      top: AppSpacingTokens.lg,
      bottom: AppSpacingTokens.sm,
    ),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}
