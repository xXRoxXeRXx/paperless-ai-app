import 'package:material_ui/material_ui.dart';

/// An icon-only button with a tooltip. Feature code uses this wrapper,
/// never Material's [IconButton] directly.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : tonal = false;

  /// On a tonal filled circle, for a button that floats above content.
  const AppIconButton.tonal({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : tonal = true;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool tonal;

  @override
  Widget build(BuildContext context) => tonal
      ? IconButton.filledTonal(
          icon: Icon(icon),
          tooltip: tooltip,
          onPressed: onPressed,
        )
      : IconButton(icon: Icon(icon), tooltip: tooltip, onPressed: onPressed);
}
