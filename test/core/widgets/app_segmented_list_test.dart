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
    expect(tester.getTopLeft(find.text('A')).dx, 16);
  });
}
