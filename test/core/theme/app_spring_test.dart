import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_spring.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';

void main() {
  late List<double> values;

  Future<void> pump(
    WidgetTester tester,
    double target, {
    SpringDescription spring = AppMotionTokens.fastSpatial,
    bool still = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: AppSpringBuilder(
        target: target,
        spring: spring,
        builder: (context, value) {
          values.add(value);
          return const SizedBox.shrink();
        },
      ),
    ),
  );

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  setUp(() => values = []);

  testWidgets('starts at its target; a spatial spring goes beyond a new one '
      'and rests exactly on it', (tester) async {
    await pump(tester, 0);
    expect(values, [0]);

    await pump(tester, 1);
    await frames(tester, 60);
    expect(values.reduce((a, b) => a > b ? a : b), greaterThan(1.02));
    expect(values.last, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('an effects spring does not go beyond its target', (
    tester,
  ) async {
    await pump(tester, 0);
    await pump(tester, 1, spring: AppMotionTokens.fastEffects);
    await frames(tester, 60);
    expect(values.every((value) => value <= 1), isTrue);
    expect(values.last, 1);
  });

  testWidgets('turning around halfway goes on from where it is', (
    tester,
  ) async {
    await pump(tester, 0);
    await pump(tester, 1);
    await frames(tester, 5);
    await pump(tester, 0);
    await frames(tester, 60);

    for (var i = 1; i < values.length; i++) {
      expect((values[i] - values[i - 1]).abs(), lessThan(0.25));
    }
    expect(values.last, 0);
  });

  testWidgets('is there at once when the device asks for less motion', (
    tester,
  ) async {
    await pump(tester, 0, still: true);
    await pump(tester, 1, still: true);
    expect(values.last, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
