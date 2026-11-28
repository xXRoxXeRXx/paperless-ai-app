import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The looks an [AppIconButton] can take.
enum _AppIconButtonVariant { standard, filled, tonal, compact, custom }

/// An icon-only button with a tooltip. Feature code uses this wrapper,
/// never Material's [IconButton] directly.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.standard;

  /// On a filled circle in the primary colour, for the main action of a
  /// control, such as sending a message.
  const AppIconButton.filled({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.filled;

  /// On a tonal filled circle, for a button that floats above content.
  const AppIconButton.tonal({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.tonal;

  /// Small and dense, for a subtle row of actions under content.
  const AppIconButton.compact({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.compact;

  /// With a custom icon widget, such as the user's avatar in an app bar.
  const AppIconButton.widget({
    super.key,
    required Widget icon,
    required this.tooltip,
    required this.onPressed,
  }) : icon = null,
       _iconWidget = icon,
       _variant = _AppIconButtonVariant.custom;

  final IconData? icon;
  final Widget? _iconWidget;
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
    _AppIconButtonVariant.custom => IconButton(
      icon: _iconWidget!,
      tooltip: tooltip,
      onPressed: onPressed,
    ),
  };
}
