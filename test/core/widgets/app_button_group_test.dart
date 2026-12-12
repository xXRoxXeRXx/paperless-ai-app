import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_button_group.dart';
import 'package:paperless_ai/core/widgets/app_scroll_edge_fade.dart';

enum _Kind { tags, correspondent, documentType }

Future<void> _pump(
  WidgetTester tester, {
  required _Kind selected,
  ValueChanged<_Kind>? onChanged,
  ThemeData? theme,
  double width = 336,
  double textScale = 1,
}) => tester.pumpWidget(
  MaterialApp(
    theme: theme ?? AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: AppButtonGroup<_Kind>(
            options: const [
              AppButtonGroupOption(value: _Kind.tags, label: 'Tags'),
              AppButtonGroupOption(
                value: _Kind.correspondent,
                label: 'Correspondent',
              ),
              AppButtonGroupOption(
                value: _Kind.documentType,
                label: 'Document type',
              ),
            ],
            selected: selected,
            onChanged: onChanged ?? (_) {},
          ),
        ),
      ),
    ),
  ),
);

/// The surface of the button labelled [label].
Material _surface(WidgetTester tester, String label) => tester.widget<Material>(
  find.ancestor(of: find.text(label), matching: find.byType(Material)).first,
);

BorderRadiusGeometry? _radius(WidgetTester tester, String label) =>
    (_surface(tester, label).shape as RoundedRectangleBorder?)?.borderRadius;

void main() {
  testWidgets('a connected button group: 40dp buttons 2dp apart, the outer '
      'corners full, the inner ones 8dp, the selected button fully round on '
      'primary', (tester) async {
    final theme = AppTheme.light();
    await _pump(tester, selected: _Kind.documentType, theme: theme);
    final scheme = theme.colorScheme;

    expect(
      _radius(tester, 'Tags'),
      const BorderRadius.horizontal(
        left: Radius.circular(20),
        right: Radius.circular(8),
      ),
    );
    expect(_radius(tester, 'Correspondent'), BorderRadius.circular(8));
    expect(_surface(tester, 'Document type').shape, const StadiumBorder());

    expect(_surface(tester, 'Tags').color, scheme.itemSurface);
    expect(
      tester.widget<Text>(find.text('Tags')).style?.color ??
          DefaultTextStyle.of(tester.element(find.text('Tags'))).style.color,
      scheme.onSurfaceVariant,
    );
    expect(_surface(tester, 'Document type').color, scheme.primary);
    expect(
      DefaultTextStyle.of(tester.element(find.text('Document type')))
          .style
          .color,
      scheme.onPrimary,
    );

    final tags = tester.getRect(
      find
          .ancestor(of: find.text('Tags'), matching: find.byType(Material))
          .first,
    );
    final correspondent = tester.getRect(
      find
          .ancestor(
            of: find.text('Correspondent'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(tags.height, 40);
    expect(correspondent.left - tags.right, 2);
  });

  testWidgets('labels are not cut off when they fit: buttons share the width '
      'by the length of their labels', (tester) async {
    // The test font's letters are 1em wide: split evenly, 600dp would cut
    // off "Correspondent" and "Document type".
    await _pump(tester, selected: _Kind.tags, width: 600);

    for (final label in ['Tags', 'Correspondent', 'Document type']) {
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.didExceedMaxLines, isFalse, reason: label);
    }
  });

  group('when the whole labels do not fit side by side', () {
    const labels = ['Tags', 'Correspondent', 'Document type'];

    bool cutOff(WidgetTester tester, String label) => tester
        .renderObject<RenderParagraph>(find.text(label))
        .didExceedMaxLines;

    testWidgets('no label is cut off and the row scrolls sideways', (
      tester,
    ) async {
      await _pump(tester, selected: _Kind.tags, width: 300, textScale: 2);
      await tester.pumpAndSettle();

      for (final label in labels) {
        expect(cutOff(tester, label), isFalse, reason: label);
        expect(tester.getSize(find.text(label)).width, greaterThan(0));
      }
      final fade = tester.state<AppScrollEdgeFadeState>(
        find.byType(AppScrollEdgeFade),
      );
      expect(fade.fadesStart, isFalse);
      expect(fade.fadesEnd, isTrue);
    });

    testWidgets('the selected button is scrolled into view', (tester) async {
      await _pump(tester, selected: _Kind.documentType, width: 300);
      await tester.pumpAndSettle();

      final row = tester.getRect(find.byType(AppButtonGroup<_Kind>));
      final selected = tester.getRect(find.text('Document type'));
      expect(selected.left, greaterThanOrEqualTo(row.left));
      expect(selected.right, lessThanOrEqualTo(row.right));
    });

    testWidgets('a button scrolled to can be selected', (tester) async {
      final picked = <_Kind>[];
      await _pump(
        tester,
        selected: _Kind.tags,
        width: 300,
        onChanged: picked.add,
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Correspondent'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Document type'));

      expect(picked, [_Kind.documentType]);
    });
  });

  testWidgets('tapping another button selects it, the selected one stays', (
    tester,
  ) async {
    final picked = <_Kind>[];
    await _pump(tester, selected: _Kind.tags, onChanged: picked.add);

    await tester.tap(find.text('Tags'));
    await tester.tap(find.text('Correspondent'));
    await tester.pumpAndSettle();

    expect(picked, [_Kind.correspondent]);
  });

  testWidgets('screen readers hear one choice of a group, checked or not', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, selected: _Kind.correspondent);

    expect(
      tester.getSemantics(find.text('Correspondent')),
      isSemantics(
        label: 'Correspondent',
        isButton: true,
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Tags')),
      isSemantics(
        label: 'Tags',
        isButton: true,
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });
}
