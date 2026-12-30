import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

const _defaultHeroTag = Object();

/// Floating action button. Feature code uses this wrapper, never Material's
/// [FloatingActionButton] directly.
class AppFab extends StatelessWidget {
  const AppFab({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.heroTag = _defaultHeroTag,
    this.backgroundColor,
    this.foregroundColor,
    this.shape,
    this.iconSize,
  }) : label = null,
       _isMenuItem = false;

  /// One item of a Material 3 FAB menu: a flat pill with [icon] and [label]
  /// in one container (`docs/design.md`, Primary create action).
  const AppFab.menuItem({
    super.key,
    required this.icon,
    required String this.label,
    required this.onPressed,
  }) : _isMenuItem = true,
       tooltip = null,
       heroTag = null,
       backgroundColor = null,
       foregroundColor = null,
       shape = null,
       iconSize = null;

  final IconData icon;
  final String? label;
  final bool _isMenuItem;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Object? heroTag;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final ShapeBorder? shape;

  /// Size of the [icon]; null for the 24dp of a Material 3 FAB.
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    if (_isMenuItem) {
      return FloatingActionButton.extended(
        heroTag: null,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const StadiumBorder(),
        extendedPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.lg,
        ),
        extendedIconLabelSpacing: AppSpacingTokens.sm,
        extendedTextStyle: Theme.of(context).textTheme.titleMedium,
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label!),
      );
    }
    return FloatingActionButton(
      heroTag: heroTag,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      shape: shape,
      tooltip: tooltip,
      onPressed: onPressed,
      child: Icon(icon, size: iconSize),
    );
  }
}
