import 'package:material_ui/material_ui.dart';

/// A tap or long-press target. Feature code uses this wrapper, never
/// [GestureDetector] or [InkWell] directly.
///
/// The default constructor has no Material ink splash, for small inline
/// elements or full-screen backdrops. [AppTapTarget.ink] draws a Material
/// ink splash bounded by [customBorder] or [borderRadius].
class AppTapTarget extends StatelessWidget {
  const AppTapTarget({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.behavior,
  }) : _ink = false,
       customBorder = null,
       borderRadius = null;

  /// A tap or long-press target with a Material ink splash.
  const AppTapTarget.ink({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.customBorder,
    this.borderRadius,
  }) : _ink = true,
       behavior = null;

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final HitTestBehavior? behavior;
  final ShapeBorder? customBorder;
  final BorderRadius? borderRadius;
  final bool _ink;

  @override
  Widget build(BuildContext context) {
    if (_ink) {
      return InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: customBorder,
        borderRadius: borderRadius,
        child: child,
      );
    }
    return GestureDetector(
      behavior: behavior,
      onTap: onTap,
      onLongPress: onLongPress,
      child: child,
    );
  }
}
