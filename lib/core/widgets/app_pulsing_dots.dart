import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A lively sign that work is in progress: [count] small accent dots that
/// hop and brighten one after the other, rising on the expressive spring
/// curve. Holds still when the device asks for less motion. Screen readers
/// read [label].
class AppPulsingDots extends StatefulWidget {
  const AppPulsingDots({super.key, required this.label, this.count = 3});

  final String label;
  final int count;

  @override
  State<AppPulsingDots> createState() => _AppPulsingDotsState();
}

class _AppPulsingDotsState extends State<AppPulsingDots>
    with SingleTickerProviderStateMixin {
  static const _dot = AppSpacingTokens.sm;

  /// How high a dot hops, at the top of its spring.
  static const _hop = AppSpacingTokens.xs + AppSpacingTokens.xxs;

  /// The part of a cycle each dot spends in the air; it rests the rest.
  static const _airborne = 0.6;

  late final _pulse = AnimationController(
    vsync: this,
    duration: AppMotionTokens.pulse,
  );

  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _pulse
        ..stop()
        ..value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Where dot [index] is in its own hop at [t]: 0 at rest, 1 at the top,
  /// beyond 1 while the spring overshoots.
  double _lift(int index, double t) {
    final phase = (t - index / (widget.count + 2)) % 1 / _airborne;
    if (phase >= 1) return 0;
    return phase < 0.5
        ? AppMotionTokens.springy.transform(phase * 2)
        : 1 - Curves.easeIn.transform((phase - 0.5) * 2);
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      container: true,
      label: widget.label,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) => SizedBox(
            height: _dot + _hop * 1.5,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < widget.count; i++)
                  _still
                      // At rest, each a little brighter than the last.
                      ? _dotAt(color, 0, (i + 1) / widget.count)
                      : _dotAt(color, _lift(i, _pulse.value)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A dot raised by [lift], as bright as [glow] (by default its lift).
  Widget _dotAt(Color color, double lift, [double? glow]) =>
      Transform.translate(
        offset: Offset(0, -_hop * lift),
        child: Container(
          width: _dot,
          height: _dot,
          margin: const EdgeInsetsDirectional.only(end: AppSpacingTokens.xs),
          decoration: BoxDecoration(
            color: color.withValues(
              alpha: 0.35 + 0.65 * (glow ?? lift).clamp(0.0, 1.0),
            ),
            shape: BoxShape.circle,
          ),
        ),
      );
}
