import 'package:material_ui/material_ui.dart';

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
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Marks the card as the item currently open, such as the Document shown
  /// beside the list on a wide screen.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: Card.filled(
        color: selected
            ? colors.secondaryContainer
            : colors.surfaceContainerHighest,
        elevation: AppCardTokens.elevation,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppCardTokens.containerRadius),
          ),
        ),
        child: onTap == null && onLongPress == null
            ? child
            : InkWell(onTap: onTap, onLongPress: onLongPress, child: child),
      ),
    );
  }
}
