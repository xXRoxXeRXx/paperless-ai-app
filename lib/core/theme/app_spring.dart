import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Moves an unbounded [AnimationController] on one of the springs of
/// `AppMotionTokens`.
extension AppSpringController on AnimationController {
  /// Springs from wherever the controller is, as fast as it is moving, to
  /// [target]: turning around halfway does not jump. With [still] (the
  /// device asks for less motion) it is there at once.
  TickerFuture springTo(
    double target,
    SpringDescription spring, {
    required bool still,
  }) {
    if (still) {
      value = target;
      return TickerFuture.complete();
    }
    return animateWith(
      SpringSimulation(spring, value, target, velocity, snapToEnd: true),
    );
  }
}

/// Follows [target] on a [spring] and rebuilds with the value it has on the
/// way; starts at the first [target]. A spatial spring goes beyond the
/// target before it rests, so [builder] clamps what must not (opacity,
/// colours, padding, corner radii). Skipped when the device asks for less
/// motion.
class AppSpringBuilder extends StatefulWidget {
  const AppSpringBuilder({
    super.key,
    required this.target,
    required this.spring,
    required this.builder,
  });

  final double target;
  final SpringDescription spring;
  final Widget Function(BuildContext context, double value) builder;

  @override
  State<AppSpringBuilder> createState() => _AppSpringBuilderState();
}

class _AppSpringBuilderState extends State<AppSpringBuilder>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.target,
  );

  @override
  void didUpdateWidget(AppSpringBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == widget.target) return;
    _controller.springTo(
      widget.target,
      widget.spring,
      still: MediaQuery.disableAnimationsOf(context),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => widget.builder(context, _controller.value),
  );
}
