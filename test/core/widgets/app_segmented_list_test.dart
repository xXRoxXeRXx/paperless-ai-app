import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';

BorderRadius _corners(WidgetTester tester, String row) {
  final material = tester.widget<Material>(
    find.ancestor(of: find.text(row), matching: find.byType(Material)).first,
  );
  return (material.shape! as RoundedRectangleBorder).borderRadius
      as BorderRadius;
}

void main() {
  testWidgets('a lazily built list rounds its outer ends large, the joins '
      'small, with a 2dp gap between rows', (tester) async {
    const rows = ['A', 'B', 'C'];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView.builder(
            padding: listPagePadding,
            itemCount: rows.length,
            itemBuilder: (context, index) => appListSegment(
              index: index,
              count: rows.length,
              child: SizedBox(height: 56, child: Text(rows[index])),
            ),
          ),
        ),
      ),
    );

    expect(_corners(tester, 'A').topLeft, const Radius.circular(16));
    expect(_corners(tester, 'A').bottomLeft, const Radius.circular(4));
    expect(_corners(tester, 'B').topLeft, const Radius.circular(4));
    expect(_corners(tester, 'B').bottomLeft, const Radius.circular(4));
    expect(_corners(tester, 'C').bottomLeft, const Radius.circular(16));
    expect(
      tester.getTopLeft(find.text('B')).dy -
          tester.getBottomLeft(find.text('A')).dy,
      2,
    );
    expect(tester.getTopLeft(find.text('A')).dx, 12);
  });

  testWidgets('at a fractional pixel ratio the segments, the gaps between '
      'them and their rows land on whole physical pixels, so their edges '
      'and text render sharp', (tester) async {
    const ratio = 2.625;
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    // 60dp is 157.5px; the top padding (4dp) is 10.5px.
    const heights = [56.0, 60.0, 56.0];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            padding: listPagePadding.copyWith(top: 4),
            children: [
              AppSegmentedList(
                children: [
                  for (final (index, height) in heights.indexed)
                    SizedBox(height: height, child: Text('Short $index')),
                ],
              ),
              const SizedBox(height: 4),
              for (final (index, height) in heights.indexed)
                appListSegment(
                  index: index,
                  count: heights.length,
                  child: SizedBox(height: height, child: Text('Lazy $index')),
                ),
            ],
          ),
        ),
      ),
    );

    void expectWhole(double logical, String what) {
      final physical = logical * ratio;
      expect(physical, closeTo(physical.roundToDouble(), 0.001), reason: what);
    }

    for (final prefix in ['Short', 'Lazy']) {
      Rect segment(int index) => tester.getRect(
        find
            .ancestor(
              of: find.text('$prefix $index'),
              matching: find.byType(Material),
            )
            .first,
      );
      final gaps = <double>{};
      for (var index = 0; index < heights.length; index++) {
        final rect = segment(index);
        expectWhole(rect.left, '$prefix $index left');
        expectWhole(rect.right, '$prefix $index right');
        expectWhole(rect.top, '$prefix $index top');
        expectWhole(rect.bottom, '$prefix $index bottom');
        final text = tester.getTopLeft(find.text('$prefix $index'));
        expectWhole(text.dx, '$prefix $index text x');
        expectWhole(text.dy, '$prefix $index text y');
        if (index > 0) {
          gaps.add(
            ((rect.top - segment(index - 1).bottom) * ratio).roundToDouble(),
          );
        }
      }
      expect(gaps, hasLength(1), reason: '$prefix: even gaps');
    }
  });

  testWidgets('a selected segment keeps the segment corners on '
      'secondaryContainer', (tester) async {
    final theme = AppTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: AppSegmentedList(
            selectedIndex: 0,
            children: [
              SizedBox(height: 56, child: Text('Active')),
              SizedBox(height: 56, child: Text('Other')),
            ],
          ),
        ),
      ),
    );

    final activeMaterial = tester.widget<Material>(
      find
          .ancestor(of: find.text('Active'), matching: find.byType(Material))
          .first,
    );
    expect(activeMaterial.color, theme.colorScheme.secondaryContainer);
    expect(_corners(tester, 'Active').topLeft, const Radius.circular(16));
    expect(_corners(tester, 'Active').bottomLeft, const Radius.circular(4));

    final otherMaterial = tester.widget<Material>(
      find
          .ancestor(of: find.text('Other'), matching: find.byType(Material))
          .first,
    );
    expect(otherMaterial.color, theme.colorScheme.itemSurface);
    expect(_corners(tester, 'Other').topLeft, const Radius.circular(4));
    expect(_corners(tester, 'Other').bottomLeft, const Radius.circular(16));
  });
}
