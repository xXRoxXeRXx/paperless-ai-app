import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Linear progress in the wavy shape of Material 3 Expressive
/// (`AppProgressBarTokens`): the active part in `primary` as a wave that
/// travels in reading direction, a gap, then the flat track in
/// `secondaryContainer`, ending in a stop indicator while the end is known.
/// Feature code uses this wrapper, never Material's
/// [LinearProgressIndicator] directly.
///
/// `material_ui` has no wavy indicator yet, so this paints its own, after
/// Compose's `LinearWavyProgressIndicator`. It holds still when the device
/// asks for less motion.
class AppProgressBar extends StatefulWidget {
  const AppProgressBar({super.key, this.value, this.semanticsLabel});

  /// How much is done, from 0 to 1; null while that is not known.
  final double? value;

  /// What is in progress, for screen readers. They hear [value] as well.
  final String? semanticsLabel;

  @override
  State<AppProgressBar> createState() => _AppProgressBarState();
}

class _AppProgressBarState extends State<AppProgressBar>
    with TickerProviderStateMixin {
  /// Where an indicator without a value stands still: its line is in the
  /// middle of the track there.
  static const _stillSeconds = 0.9;

  late final Ticker _ticker = createTicker(
    (elapsed) => _seconds.value =
        _startSeconds + elapsed.inMicroseconds / Duration.microsecondsPerSecond,
  );
  final _seconds = ValueNotifier<double>(0);
  double _startSeconds = 0;

  /// The height of the wave, from 0 (flat) to 1.
  late final AnimationController _amplitude = AnimationController(
    vsync: this,
    duration: Durations.long2,
  )..addStatusListener((_) => _syncTicker());
  double? _targetAmplitude;
  bool _still = false;

  double? get _value => widget.value?.clamp(0.0, 1.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(AppProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final value = _value;
    final target =
        value == null ||
            (value > AppProgressBarTokens.waveFrom &&
                value < AppProgressBarTokens.waveUntil)
        ? 1.0
        : 0.0;
    if (_still || _targetAmplitude == null) {
      _amplitude.value = target;
    } else if (target != _targetAmplitude) {
      _amplitude.animateTo(
        target,
        curve: target == 1 ? Easing.standard : Easing.emphasizedAccelerate,
      );
    }
    _targetAmplitude = target;
    _syncTicker();
  }

  /// The wave travels only while there is one to see.
  void _syncTicker() {
    final moves = !_still && (_targetAmplitude != 0 || _amplitude.isAnimating);
    if (moves && !_ticker.isActive) {
      _startSeconds = _seconds.value;
      _ticker.start();
    } else if (!moves && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _amplitude.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = _value;
    final known = value != null;
    return Semantics(
      label: widget.semanticsLabel,
      role: known ? SemanticsRole.progressBar : SemanticsRole.loadingSpinner,
      minValue: known ? '0' : null,
      maxValue: known ? '100' : null,
      value: known ? '${(value * 100).round()}' : null,
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: AppProgressBarTokens.height,
          child: CustomPaint(
            painter: _WavyProgressPainter(
              value: value,
              seconds: _seconds,
              amplitude: _amplitude,
              still: _still,
              activeColor: colors.primary,
              trackColor: colors.secondaryContainer,
              textDirection: Directionality.of(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// An [AppProgressBar] for the bottom of an app bar. It takes no height of
/// its own and lies over the app bar's lower edge, below the buttons, so the
/// content under the app bar does not jump when it comes and goes.
class AppBarProgressBar extends StatelessWidget implements PreferredSizeWidget {
  const AppBarProgressBar({super.key, this.value, this.semanticsLabel});

  final double? value;
  final String? semanticsLabel;

  @override
  Size get preferredSize => Size.zero;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 0,
    child: OverflowBox(
      alignment: Alignment.bottomCenter,
      minHeight: AppProgressBarTokens.height,
      maxHeight: AppProgressBarTokens.height,
      child: AppProgressBar(value: value, semanticsLabel: semanticsLabel),
    ),
  );
}

class _WavyProgressPainter extends CustomPainter {
  _WavyProgressPainter({
    required this.value,
    required this.seconds,
    required this.amplitude,
    required this.still,
    required this.activeColor,
    required this.trackColor,
    required this.textDirection,
  }) : super(repaint: Listenable.merge([seconds, amplitude]));

  final double? value;
  final ValueNotifier<double> seconds;
  final Animation<double> amplitude;
  final bool still;
  final Color activeColor;
  final Color trackColor;
  final TextDirection textDirection;

  /// One round of the two lines that run along the track while the value is
  /// not known, and when the head and the tail of each start and how long
  /// they take, in milliseconds (Compose `ProgressIndicator.kt`).
  static const _round = 1750;
  static const _firstHead = (0, 1000);
  static const _firstTail = (250, 1000);
  static const _secondHead = (650, 850);
  static const _secondTail = (900, 850);

  static double _at(double milliseconds, (int, int) timing) => Easing
      .emphasizedAccelerate
      .transform(((milliseconds - timing.$1) / timing.$2).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn left to right, mirrored for right-to-left.
    if (textDirection == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final time = still && value == null
        ? _AppProgressBarState._stillSeconds
        : seconds.value;
    final active = <(double, double)>[];
    if (value case final value?) {
      active.add((0, value));
    } else {
      final milliseconds = time * 1000 % _round;
      active
        ..add((_at(milliseconds, _secondTail), _at(milliseconds, _secondHead)))
        ..add((_at(milliseconds, _firstTail), _at(milliseconds, _firstHead)));
    }

    // The track fills whatever the active parts and the gaps around them
    // leave free.
    var trackStart = 0.0;
    for (final (from, to) in active) {
      if (to <= from) continue;
      final start = from * size.width;
      final end = to * size.width;
      _drawTrack(canvas, size, trackStart, start - AppProgressBarTokens.gap);
      _drawWave(canvas, size, start, end, time);
      trackStart = end + AppProgressBarTokens.gap;
    }
    _drawTrack(canvas, size, trackStart, size.width);
    if (value != null) {
      const radius = AppProgressBarTokens.stopSize / 2;
      canvas.drawCircle(
        Offset(size.width - radius, size.height / 2),
        radius,
        Paint()..color = activeColor,
      );
    }
  }

  void _drawTrack(Canvas canvas, Size size, double start, double end) =>
      _drawFlat(canvas, size, start, end, trackColor);

  void _drawFlat(
    Canvas canvas,
    Size size,
    double start,
    double end,
    Color color,
  ) {
    if (end <= start) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          start,
          (size.height - AppProgressBarTokens.thickness) / 2,
          end,
          (size.height + AppProgressBarTokens.thickness) / 2,
        ),
        const Radius.circular(AppProgressBarTokens.thickness / 2),
      ),
      Paint()..color = color,
    );
  }

  void _drawWave(
    Canvas canvas,
    Size size,
    double start,
    double end,
    double time,
  ) {
    const cap = AppProgressBarTokens.thickness / 2;
    final height = AppProgressBarTokens.amplitude * amplitude.value;
    // Too short for the round ends of a line, or flat.
    if (end - start <= 2 * cap || height == 0) {
      _drawFlat(canvas, size, start, end, activeColor);
      return;
    }
    final wavelength = value == null
        ? AppProgressBarTokens.indeterminateWavelength
        : AppProgressBarTokens.wavelength;
    // The wave travels one wavelength a second.
    double y(double x) =>
        size.height / 2 +
        height * math.sin(2 * math.pi * (x / wavelength - time));
    final path = Path()..moveTo(start + cap, y(start + cap));
    for (var x = start + cap + 1; x < end - cap; x++) {
      path.lineTo(x, y(x));
    }
    path.lineTo(end - cap, y(end - cap));
    canvas.drawPath(
      path,
      Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppProgressBarTokens.thickness
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_WavyProgressPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.still != still ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.textDirection != textDirection;
}
