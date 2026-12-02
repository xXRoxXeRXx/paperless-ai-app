import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A Material 3 list subheader above a group of rows: `titleSmall` in the
/// `primary` colour, inset 16dp from the start so it lines up with the
/// text of the rows below, with the space to the group before it. Feature
/// code uses this instead of styling a [Text].
///
/// An [action], such as a text button clearing the group, sits at the end
/// of the line.
class AppSectionHeading extends StatelessWidget {
  const AppSectionHeading(this.text, {super.key, this.action});

  final String text;

  /// Shown at the end of the heading; null for none.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    if (action == null) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacingTokens.md,
          AppSpacingTokens.lg,
          AppSpacingTokens.md,
          AppSpacingTokens.sm,
        ),
        child: heading,
      );
    }
    // The button brings its own padding and height, so the line keeps
    // less of its own.
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacingTokens.md,
        AppSpacingTokens.sm,
        AppSpacingTokens.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(child: heading),
          action!,
        ],
      ),
    );
  }
}
