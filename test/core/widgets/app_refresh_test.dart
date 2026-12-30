import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_refresh.dart';

void main() {
  late int refreshes;
  late Completer<void> refresh;

  setUp(() => refreshes = 0);

  Future<void> pump(
    WidgetTester tester, {
    bool enabled = true,
    double edgeOffset = 0,
    bool still = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: Scaffold(
        body: AppRefresh(
          enabled: enabled,
          edgeOffset: edgeOffset,
          onRefresh: () {
            refreshes++;
            return (refresh = Completer<void>()).future;
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: 50,
            itemBuilder: (context, i) =>
                SizedBox(height: 60, child: Text('Row $i')),
          ),
        ),
      ),
    ),
  );

  final indicator = find.byType(LoadingIndicator);
  double? value(WidgetTester tester) =>
      tester.widget<LoadingIndicator>(indicator).value;

  // The viewport is 600dp high: letting go refreshes from 100dp on.
  Future<TestGesture> pull(WidgetTester tester, double distance) async {
    final gesture = await tester.startGesture(const Offset(400, 200));
    // The first 20dp or so only start the drag.
    await gesture.moveBy(const Offset(0, 30));
    for (var moved = 0.0; moved < distance; moved += 10) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    return gesture;
  }

  final platforms = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });

  testWidgets('the indicator follows the pull, keeps moving while refreshing '
      'and goes when it is done', (tester) async {
    await pump(tester, edgeOffset: 24);
    expect(indicator, findsNothing);

    final gesture = await pull(tester, 30);
    final early = value(tester)!;
    expect(early, inExclusiveRange(0, 1));
    final earlyTop = tester.getTopLeft(indicator).dy;
    for (var i = 0; i < 40; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(value(tester), greaterThan(early));
    expect(tester.getTopLeft(indicator).dy, greaterThan(earlyTop));
    expect(refreshes, 0);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 16));
    expect(refreshes, 1);
    expect(value(tester), isNull, reason: 'moves on its own');
    expect(tester.getSize(indicator), const Size(48, 48));
    expect(tester.getCenter(indicator).dy, closeTo(24 + 80 - 24, 0.01));

    refresh.complete();
    await tester.pumpAndSettle();
    expect(indicator, findsNothing);
    expect(refreshes, 1);
  }, variant: platforms);

  testWidgets('letting go early cancels', (tester) async {
    await pump(tester);
    final gesture = await pull(tester, 30);
    expect(indicator, findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(refreshes, 0);
    expect(indicator, findsNothing);
  }, variant: platforms);

  testWidgets('pushing back up before letting go cancels, and a later pull '
      'refreshes', (tester) async {
    await pump(tester);
    final gesture = await pull(tester, 300);
    for (var i = 0; i < 32; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshes, 0);
    expect(indicator, findsNothing);

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    scrollable.position.jumpTo(0);
    await tester.pump();
    await (await pull(tester, 300)).up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(refreshes, 1);
    refresh.complete();
    await tester.pumpAndSettle();
    expect(indicator, findsNothing);
  });

  testWidgets('disabled it neither shows nor refreshes, and switching keeps '
      'the scroll position', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
    expect(position, greaterThan(0));

    await pump(tester, enabled: false);
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      position,
    );

    tester.state<ScrollableState>(find.byType(Scrollable)).position.jumpTo(0);
    await tester.pump();
    final gesture = await pull(tester, 300);
    expect(indicator, findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshes, 0);
  });

  testWidgets('screen readers hear the refresh', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await tester.fling(find.text('Row 3'), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 16));

    expect(refreshes, 1);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Refresh')).role,
      SemanticsRole.loadingSpinner,
    );
    refresh.complete();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('it holds still while refreshing when the device asks for less '
      'motion', (tester) async {
    await pump(tester, still: true);
    await tester.fling(find.text('Row 3'), const Offset(0, 400), 1000);
    // Would time out if the shape went on.
    await tester.pumpAndSettle();

    expect(refreshes, 1);
    expect(indicator, findsOneWidget);
    refresh.complete();
    await tester.pumpAndSettle();
    expect(indicator, findsNothing);
  });
}
