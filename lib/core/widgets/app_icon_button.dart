import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The looks an [AppIconButton] can take.
enum _AppIconButtonVariant { standard, filled, tonal, compact, badge, custom }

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

  /// The Material 3 extra-small icon button (`AppIconButtonTokens`): a
  /// 32dp container with a 20dp icon in `onSurfaceVariant`, for a subtle
  /// row of actions under content. Its touch target stays 48dp.
  const AppIconButton.compact({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.compact;

  /// A small circle in the light accent colour with the icon in the accent
  /// colour, so it stands out from a picture that is mostly white paper,
  /// for a button in its corner. Its touch target stays 48dp.
  const AppIconButton.badge({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
  }) : _iconWidget = null,
       _variant = _AppIconButtonVariant.badge;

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
      style: IconButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        iconSize: AppIconButtonTokens.xSmallIcon,
        minimumSize: const Size.square(AppIconButtonTokens.xSmallContainer),
        fixedSize: const Size.square(AppIconButtonTokens.xSmallContainer),
        padding: const EdgeInsets.all(AppIconButtonTokens.xSmallPadding),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      tooltip: tooltip,
      onPressed: onPressed,
    ),
    _AppIconButtonVariant.badge => IconButton(
      icon: Icon(icon),
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        foregroundColor: Theme.of(context).colorScheme.primary,
        iconSize: AppIconButtonTokens.badgeIcon,
        minimumSize: const Size.square(AppIconButtonTokens.badgeContainer),
        fixedSize: const Size.square(AppIconButtonTokens.badgeContainer),
        padding: EdgeInsets.zero,
        // Exactly 24dp, whatever the platform's density.
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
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
