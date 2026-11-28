import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A Material 3 list subheader above a group of rows: `titleSmall` in the
/// `primary` colour, inset 16dp from the start so it lines up with the
/// text of the rows below, with the space to the group before it. Feature
/// code uses this instead of styling a [Text].
class AppSectionHeading extends StatelessWidget {
  const AppSectionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacingTokens.md,
        AppSpacingTokens.lg,
        AppSpacingTokens.md,
        AppSpacingTokens.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
