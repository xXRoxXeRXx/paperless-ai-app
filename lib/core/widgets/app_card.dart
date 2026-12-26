import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// A Material 3 filled card (`docs/design.md`, Cards). Feature code uses
/// this wrapper, never Material's [Card] directly.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.gradient,
    this.radius = AppCardTokens.containerRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Marks the card as the item currently open, such as the Document shown
  /// beside the list on a wide screen.
  final bool selected;

  /// Fills the card in place of its colour, for the one card of a screen
  /// that stands out.
  final Gradient? gradient;

  /// Corner radius of the card.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final content = onTap == null && onLongPress == null
        ? child
        : InkWell(onTap: onTap, onLongPress: onLongPress, child: child);
    return Semantics(
      selected: selected,
      child: Card.filled(
        color: selected ? colors.secondaryContainer : colors.cardSurface,
        elevation: AppCardTokens.elevation,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        child: gradient == null
            ? content
            : Ink(
                decoration: BoxDecoration(gradient: gradient),
                child: content,
              ),
      ),
    );
  }
}
