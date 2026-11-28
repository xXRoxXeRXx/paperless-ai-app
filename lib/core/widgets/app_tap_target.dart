import 'package:material_ui/material_ui.dart';

/// A tap or long-press target without a Material ink splash, for small
/// inline elements or full-screen backdrops. Feature code uses this wrapper,
/// never [GestureDetector] directly.
class AppTapTarget extends StatelessWidget {
  const AppTapTarget({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.behavior,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final HitTestBehavior? behavior;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: behavior,
    onTap: onTap,
    onLongPress: onLongPress,
    child: child,
  );
}
