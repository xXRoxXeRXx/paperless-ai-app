import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_progress_bar.dart';

final _theme = AppTheme.light();
final _boundary = GlobalKey();

Future<void> _pump(
  WidgetTester tester,
  Widget bar, {
  bool still = false,
  TextDirection direction = TextDirection.ltr,
}) => tester.pumpWidget(
  MaterialApp(
    theme: _theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: Directionality(textDirection: direction, child: child!),
    ),
    home: Scaffold(
      body: Center(
        child: RepaintBoundary(
          key: _boundary,
          child: SizedBox(width: 200, child: bar),
        ),
      ),
    ),
  ),
);

/// The painted bar, one pixel per dp.
Future<ByteData> _pixels(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final image =
          await (_boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      return data!;
    }))!;

/// The rows of column [x] painted in about [color].
List<int> _rows(ByteData pixels, int x, Color color) => [
  for (var y = 0; y < 10; y++)
    if (Color.fromARGB(
          pixels.getUint8((y * 200 + x) * 4 + 3),
          pixels.getUint8((y * 200 + x) * 4),
          pixels.getUint8((y * 200 + x) * 4 + 1),
          pixels.getUint8((y * 200 + x) * 4 + 2),
        )
        case final c
        when (c.r - color.r).abs() < 0.03 &&
            (c.g - color.g).abs() < 0.03 &&
            (c.b - color.b).abs() < 0.03 &&
            c.a > 0.95)
      y,
];

void main() {
  final active = _theme.colorScheme.primary;
  final track = _theme.colorScheme.secondaryContainer;

  testWidgets('a known progress is a wave up to its share, a gap, the flat '
      '4dp track and a stop indicator', (tester) async {
    await _pump(tester, const AppProgressBar(value: 0.5), still: true);
    expect(tester.getSize(find.byType(AppProgressBar)), const Size(200, 10));

    final pixels = await _pixels(tester);
    final middles = {
      for (var x = 4; x < 96; x++)
        if (_rows(pixels, x, active) case final rows when rows.isNotEmpty)
          (rows.first + rows.last) / 2,
    };
    expect(middles.length, greaterThan(3), reason: 'the line swings');
    for (final x in [101, 102]) {
      expect(_rows(pixels, x, active), isEmpty);
      expect(_rows(pixels, x, track), isEmpty);
    }
    expect(_rows(pixels, 150, track), [3, 4, 5, 6]);
    expect(_rows(pixels, 198, active), isNotEmpty);
  });

  testWidgets('right-to-left it runs from the right', (tester) async {
    await _pump(
      tester,
      const AppProgressBar(value: 0.25),
      still: true,
      direction: TextDirection.rtl,
    );

    final pixels = await _pixels(tester);
    expect(_rows(pixels, 170, active), isNotEmpty);
    expect(_rows(pixels, 100, track), [3, 4, 5, 6]);
    expect(_rows(pixels, 1, active), isNotEmpty, reason: 'stop indicator');
  });

  testWidgets('close to the start and the end it is flat and does not move', (
    tester,
  ) async {
    for (final value in [0.05, 0.98]) {
      await _pump(tester, AppProgressBar(value: value));
      await tester.pumpAndSettle();
      expect(_rows(await _pixels(tester), 5, active), [
        3,
        4,
        5,
        6,
      ], reason: '$value');
    }
  });

  testWidgets('the wave travels, but holds still when the device asks for '
      'less motion', (tester) async {
    for (final value in [0.5, null]) {
      await _pump(tester, AppProgressBar(value: value));
      await tester.pump(const Duration(milliseconds: 600));
      final before = await _pixels(tester);
      await tester.pump(const Duration(milliseconds: 300));
      final after = await _pixels(tester);
      expect(
        after.buffer.asUint8List(),
        isNot(before.buffer.asUint8List()),
        reason: '$value',
      );

      await _pump(tester, AppProgressBar(value: value), still: true);
      // Would time out if it went on.
      await tester.pumpAndSettle();
      final still = await _pixels(tester);
      expect(
        [for (var x = 0; x < 200; x++) ..._rows(still, x, active)],
        isNotEmpty,
        reason: '$value: still shows something',
      );
    }
  });

  testWidgets('screen readers hear the label and the value', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const AppProgressBar(value: 0.42, semanticsLabel: 'Uploading'),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Uploading'));
    expect(node.value, '42');
    expect(node.role, ui.SemanticsRole.progressBar);

    await _pump(tester, const AppProgressBar(semanticsLabel: 'Processing'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Processing')).role,
      ui.SemanticsRole.loadingSpinner,
    );
    handle.dispose();
  });

  testWidgets('under an app bar it lies over the lower edge, and the content '
      'below stays where it is', (tester) async {
    Future<void> page({required bool working}) => tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Scaffold(
          appBar: AppBar(
            title: const Text('Title'),
            bottom: working ? const AppBarProgressBar() : null,
          ),
          body: const Align(
            alignment: Alignment.topCenter,
            child: Text('Content'),
          ),
        ),
      ),
    );
    await page(working: false);
    final content = tester.getTopLeft(find.text('Content'));
    final bar = tester.getRect(find.byType(AppBar));

    await page(working: true);
    expect(tester.getTopLeft(find.text('Content')), content);
    final progress = tester.getRect(find.byType(AppProgressBar));
    expect(progress.bottom, bar.bottom);
    expect(progress.size, Size(bar.width, 10));
  });
}
