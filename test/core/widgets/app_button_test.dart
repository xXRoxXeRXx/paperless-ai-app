import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_button.dart';
import 'package:paperless_ai/core/widgets/app_icon_button.dart';

Future<void> _pump(WidgetTester tester, Widget button) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: button)),
  ),
);

/// The surface of the only button on the screen.
Finder _surface(Type button) =>
    find.descendant(of: find.byType(button), matching: find.byType(Material));

ShapeBorder? _shape(WidgetTester tester, Type button) =>
    tester.widget<Material>(_surface(button)).shape;

const _pressed = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(8)),
);

void main() {
  void press() {}

  for (final onPressed in [press, null]) {
    testWidgets('See all is set in Roboto Bold and in the colour of a text '
        'button, ${onPressed == null ? 'disabled' : 'enabled'}', (
      tester,
    ) async {
      TextStyle shown(String label) => tester
          .widget<RichText>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      await _pump(
        tester,
        Column(
          children: [
            AppButton.seeAll(label: 'See all', onPressed: onPressed),
            AppButton(
              label: 'Open',
              style: AppButtonStyle.text,
              onPressed: onPressed,
            ),
          ],
        ),
      );

      final seeAll = shown('See all');
      final plain = shown('Open');
      expect(seeAll.fontWeight, FontWeight.w700);
      expect(seeAll.color, plain.color);
      expect(seeAll.fontSize, plain.fontSize);
      expect(seeAll.fontFamily, 'Roboto');
    });
  }

  final buttons = <String, (Widget, Size)>{
    for (final style in AppButtonStyle.values)
      'a ${style.name} button': (
        AppButton(label: 'OK', style: style, onPressed: press),
        const Size(64, 40),
      ),
    'an icon button': (
      AppIconButton(icon: Icons.add, tooltip: 'Add', onPressed: press),
      const Size.square(40),
    ),
    'a filled icon button': (
      AppIconButton.filled(icon: Icons.add, tooltip: 'Add', onPressed: press),
      const Size.square(40),
    ),
    'a tonal icon button': (
      AppIconButton.tonal(icon: Icons.add, tooltip: 'Add', onPressed: press),
      const Size.square(40),
    ),
    'a compact icon button': (
      AppIconButton.compact(icon: Icons.add, tooltip: 'Add', onPressed: press),
      const Size.square(32),
    ),
    'a badge icon button': (
      AppIconButton.badge(icon: Icons.add, tooltip: 'Add', onPressed: press),
      const Size.square(24),
    ),
  };

  for (final MapEntry(key: name, value: (button, size)) in buttons.entries) {
    testWidgets('$name is fully round at rest and morphs to 8dp corners while '
        'pressed, keeping its size and 48dp touch target', (tester) async {
      final type = button.runtimeType;
      await _pump(tester, button);

      expect(_shape(tester, type), const StadiumBorder());
      expect(tester.getSize(_surface(type)), size);
      expect(tester.getSize(find.byType(type)).height, 48);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(type)),
      );
      // Long enough to count as a press (the tooltip's long press competes
      // for it), too short to be that long press.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 250));
      expect(_shape(tester, type), _pressed);
      expect(tester.getSize(_surface(type)), size);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(_shape(tester, type), const StadiumBorder());
    });
  }

  testWidgets('a button has 16dp around its content and a 20dp icon', (
    tester,
  ) async {
    await _pump(
      tester,
      AppButton(label: 'Try again', icon: Icons.refresh, onPressed: press),
    );

    final surface = tester.getRect(_surface(AppButton));
    final icon = tester.getRect(find.byType(Icon));
    expect(icon.size, const Size.square(20));
    expect(icon.left - surface.left, 16);
    expect(surface.right - tester.getRect(find.text('Try again')).right, 16);
  });

  testWidgets('a disabled text button has no container', (tester) async {
    await _pump(
      tester,
      const AppButton(
        label: 'Clear',
        style: AppButtonStyle.text,
        onPressed: null,
      ),
    );

    expect(
      tester.widget<Material>(_surface(AppButton)).color,
      Colors.transparent,
    );
  });
}
