import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_scroll_edge_fade.dart';

Future<void> _pumpRow(
  WidgetTester tester,
  int items, {
  TextDirection direction = TextDirection.ltr,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Directionality(
      textDirection: direction,
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: AppScrollEdgeFade(
              builder: (context, controller) => SingleChildScrollView(
                controller: controller,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < items; i++)
                      SizedBox(width: 100, height: 40, child: Text('Item $i')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

AppScrollEdgeFadeState _fade(WidgetTester tester) =>
    tester.state(find.byType(AppScrollEdgeFade));

(bool, bool) _sides(WidgetTester tester) =>
    (_fade(tester).fadesStart, _fade(tester).fadesEnd);

void main() {
  testWidgets('a row that fits fades neither side', (tester) async {
    await _pumpRow(tester, 3);
    await tester.pump();

    expect(_sides(tester), (false, false));
  });

  testWidgets('the end fades while more lies beyond it, the start once '
      'scrolled on', (tester) async {
    await _pumpRow(tester, 6);
    await tester.pump();
    expect(_sides(tester), (false, true));

    await tester.drag(find.text('Item 1'), const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(_sides(tester), (true, true));

    await tester.drag(find.text('Item 3'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(_sides(tester), (true, false));
  });

  testWidgets('a row that grows past the edge starts to fade', (tester) async {
    await _pumpRow(tester, 2);
    await tester.pump();
    expect(_sides(tester), (false, false));

    await _pumpRow(tester, 5);
    await tester.pump();
    expect(_sides(tester), (false, true));
  });

  testWidgets('right to left, the row still fades at its end', (tester) async {
    await _pumpRow(tester, 6, direction: TextDirection.rtl);
    await tester.pump();

    expect(_sides(tester), (false, true));
  });
}
