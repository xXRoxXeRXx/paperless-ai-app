import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';

/// The Ink frame: a fill (the Ink surface unless [color] is given) inside
/// a 1px hairline (the Ink border unless [borderColor] is given), with
/// the content clipped to its shape. Feature code uses this for framed
/// content that is not a card (an answer, a file, a round mark), never a
/// hand-built decoration.
///
/// With a [duration], changes of size and colours animate.
///
/// Legacy: the older Ink look, kept only for screens not yet migrated
/// (`docs/design.md`, "Not yet migrated"). New code uses the Material 3
/// surfaces and patterns there instead of a hairline frame.
class AppFrame extends StatelessWidget {
  /// A rounded rectangle with [borderRadius], [AppRadii.large] by default.
  const AppFrame({
    super.key,
    required this.child,
    this.borderRadius = AppRadii.large,
    this.padding,
    this.width,
    this.color,
    this.borderColor,
    this.duration = Duration.zero,
  }) : height = null,
       _circle = false;

  /// A circle [size] across, its [child] centred.
  const AppFrame.circle({
    super.key,
    required double size,
    required this.child,
    this.color,
    this.borderColor,
    this.duration = Duration.zero,
  }) : borderRadius = BorderRadius.zero,
       padding = null,
       width = size,
       height = size,
       _circle = true;

  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final Color? color;
  final Color? borderColor;
  final Duration duration;
  final bool _circle;

  ShapeBorder _shape(BorderSide side) => _circle
      ? CircleBorder(side: side)
      : RoundedRectangleBorder(borderRadius: borderRadius, side: side);

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final side = BorderSide(
      color: borderColor ?? ink.border,
      width: AppSizeTokens.hairline,
    );
    return AnimatedContainer(
      duration: duration,
      curve: AppMotionTokens.standard,
      width: width,
      height: height,
      padding: padding,
      alignment: _circle ? Alignment.center : null,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: color ?? ink.surface,
        shape: _shape(BorderSide.none),
      ),
      // The hairline is drawn above the content, so content that fills
      // the frame (a file) cannot cover it.
      foregroundDecoration: ShapeDecoration(shape: _shape(side)),
      child: child,
    );
  }
}
