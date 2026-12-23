import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Stands in for a line of text that is still loading, such as the tag
/// names of a Document row while the names are on their way: a rounded bar
/// as tall as a line of [style] (the surrounding text style by default),
/// [widthFactor] of the width available, on `surfaceContainerHighest`.
/// Screen readers skip it.
class AppTextPlaceholder extends StatelessWidget {
  const AppTextPlaceholder({super.key, this.style, this.widthFactor = 0.5});

  final TextStyle? style;

  /// How much of the available width the bar takes, from 0 to 1.
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ExcludeSemantics(
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: widthFactor,
        child: Stack(
          children: [
            // An empty line of [style] gives the bar the height of the text
            // it stands in for, at any text scale.
            SizedBox(
              width: double.infinity,
              child: Text(' ', style: style),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacingTokens.xxs,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(
                      AppShapeTokens.extraSmall,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
