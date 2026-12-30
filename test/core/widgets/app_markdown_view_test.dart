import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_markdown_view.dart';

const _longCell =
    'Kein Zuschlag, weil die Rechnung vor dem Stichtag bezahlt wurde und '
    'der Anbieter keine weiteren Gebühren erhebt';

const _wideTable =
    '| Bill | Due | Amount | Surcharge |\n'
    '| --- | --- | --- | --- |\n'
    '| Water | 2026-03-14 | 40 EUR | $_longCell |\n';

Future<void> _pumpNarrow(
  WidgetTester tester,
  String data, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 800),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AppMarkdownView(data: data),
          ),
        ),
      ),
    ),
  );
}

ScrollableState _tableScrollable(WidgetTester tester) => tester.state(
  find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
    ),
    matching: find.byType(Scrollable),
  ),
);

void main() {
  testWidgets('headings and table headers take the emphasised styles of the '
      'type scale', (tester) async {
    await _pumpNarrow(tester, '# Title');
    final theme = Theme.of(tester.element(find.byType(AppMarkdownView)));
    final text = theme.textTheme;
    final sheet = appMarkdownStyleSheet(theme);

    for (final (style, expected) in [
      (sheet.h1, text.headlineSmallEmphasized),
      (sheet.h2, text.titleLargeEmphasized),
      (sheet.h3, text.titleMediumEmphasized),
      (sheet.h4, text.titleSmallEmphasized),
      (sheet.h5, text.titleSmallEmphasized),
      (sheet.h6, text.titleSmallEmphasized),
      (sheet.tableHead, text.bodyLargeEmphasized),
    ]) {
      expect(style!.fontWeight, expected!.fontWeight);
      expect(style.fontSize, expected.fontSize);
      expect(style.color, theme.colorScheme.onSurface);
    }
  });

  testWidgets('a table wider than the view scrolls under a visible scrollbar', (
    tester,
  ) async {
    await _pumpNarrow(tester, _wideTable);

    final position = _tableScrollable(tester).position;
    expect(position.maxScrollExtent, greaterThan(0));
    // The Markdown package's own Material scrollbar builds on RawScrollbar.
    final scrollbar = tester.widget<RawScrollbar>(
      find.ancestor(
        of: find.byType(Table),
        matching: find.byWidgetPredicate((w) => w is RawScrollbar),
      ),
    );
    expect(scrollbar.thumbVisibility, isTrue);

    // Scrolling to the end brings the last column fully into view.
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    final cell = tester.getRect(find.text(_longCell, findRichText: true));
    expect(cell.right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long cell wraps instead of widening its column', (
    tester,
  ) async {
    await _pumpNarrow(tester, _wideTable);

    final cell = tester.getSize(find.text(_longCell, findRichText: true));
    final line = tester.getSize(find.text('Water', findRichText: true));
    // Capped at 16 times the body font size: the text spans several lines.
    expect(cell.width, lessThanOrEqualTo(16 * 16));
    expect(cell.height, greaterThan(line.height * 2));
  });

  testWidgets('the cell cap grows with the text size', (tester) async {
    await _pumpNarrow(tester, _wideTable, textScale: 2);

    final cell = tester.getSize(find.text(_longCell, findRichText: true));
    expect(cell.width, greaterThan(16 * 16));
    expect(cell.width, lessThanOrEqualTo(16 * 16 * 2));
  });

  testWidgets('a table that fits does not scroll', (tester) async {
    await _pumpNarrow(
      tester,
      '| Bill | Amount |\n| --- | --- |\n| Water | 40 |',
    );

    expect(_tableScrollable(tester).position.maxScrollExtent, 0);
  });
}
