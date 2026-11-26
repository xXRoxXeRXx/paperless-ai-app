import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The looks an [AppIconButton] can take.
enum _AppIconButtonVariant { standard, filled, tonal, compact }

/// An icon-only button with a tooltip. Feature code uses this wrapper,
/// never Material's [IconButton] directly.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _variant = _AppIconButtonVariant.standard;

  /// On a filled circle in the primary colour, for the main action of a
  /// control, such as sending a message.
  const AppIconButton.filled({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _variant = _AppIconButtonVariant.filled;

  /// On a tonal filled circle, for a button that floats above content.
  const AppIconButton.tonal({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _variant = _AppIconButtonVariant.tonal;

  /// Small and dense, for a subtle row of actions under content.
  const AppIconButton.compact({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _variant = _AppIconButtonVariant.compact;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final _AppIconButtonVariant _variant;

  @override
  Widget build(BuildContext context) => switch (_variant) {
    _AppIconButtonVariant.standard => IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
    ),
    _AppIconButtonVariant.filled => IconButton.filled(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
    ),
    _AppIconButtonVariant.tonal => IconButton.filledTonal(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
    ),
    _AppIconButtonVariant.compact => IconButton(
      icon: Icon(icon),
      iconSize: AppSizeTokens.iconSmall,
      visualDensity: VisualDensity.compact,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      tooltip: tooltip,
      onPressed: onPressed,
    ),
  };
}
