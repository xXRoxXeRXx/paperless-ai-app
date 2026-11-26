import 'package:material_ui/material_ui.dart';

/// An icon-only button with a tooltip. Feature code uses this wrapper,
/// never Material's [IconButton] directly.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : tonal = false,
       compact = false;

  /// On a tonal filled circle, for a button that floats above content.
  const AppIconButton.tonal({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : tonal = true,
       compact = false;

  /// Small and dense, for a subtle row of actions under content.
  const AppIconButton.compact({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : tonal = false,
       compact = true;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool tonal;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (tonal) {
      return IconButton.filledTonal(
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: onPressed,
      );
    }
    if (compact) {
      return IconButton(
        icon: Icon(icon),
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        tooltip: tooltip,
        onPressed: onPressed,
      );
    }
    return IconButton(icon: Icon(icon), tooltip: tooltip, onPressed: onPressed);
  }
}
