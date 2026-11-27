import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';

/// Shows a snack bar with [message] (and an action labelled [action]) as
/// the app's screens do: a plain [SnackBar] that leaves its look to the
/// theme.
Future<void> _show(
  WidgetTester tester,
  String message, {
  String? action,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(brightness, AppAccent.iris),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(message),
                action: action == null
                    ? null
                    : SnackBarAction(label: action, onPressed: () {}),
              ),
            ),
            child: const Text('show'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('show'));
  await tester.pumpAndSettle();
}

Material _container(WidgetTester tester) => tester.widget<Material>(
  find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
      .first,
);

Rect _containerRect(WidgetTester tester) => tester.getRect(
  find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
      .first,
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('a snack bar in ${brightness.name} mode is the Material 3 '
        'snackbar: inverseSurface container, 4dp corners, level 3 '
        'elevation, bodyMedium inverseOnSurface text, inversePrimary '
        'action', (tester) async {
      await _show(tester, 'Saved', action: 'Undo', brightness: brightness);
      final colors = AppTheme.build(brightness, AppAccent.iris).colorScheme;

      final container = _container(tester);
      expect(container.color, colors.inverseSurface);
      expect(container.elevation, 6);
      expect(
        (container.shape! as RoundedRectangleBorder).borderRadius,
        const BorderRadius.all(Radius.circular(4)),
      );

      final text = tester.widget<DefaultTextStyle>(
        find
            .ancestor(
              of: find.text('Saved'),
              matching: find.byType(DefaultTextStyle),
            )
            .first,
      );
      expect(text.style.color, colors.onInverseSurface);
      expect(text.style.fontSize, 14);
      expect(text.style.height, closeTo(20 / 14, 0.01));

      final action = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(SnackBarAction),
          matching: find.byType(RichText),
        ),
      );
      expect(action.text.style!.color, colors.inversePrimary);
      expect(action.text.style!.fontSize, 14);
      expect(action.text.style!.fontWeight, FontWeight.w500);
    });
  }

  testWidgets('it floats 12dp from the screen edges', (tester) async {
    await _show(tester, 'Saved');

    final rect = _containerRect(tester);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(rect.left, 12);
    expect(rect.right, screen.width - 12);
    expect(rect.bottom, screen.height - 12);
  });

  testWidgets('one line is 48dp high', (tester) async {
    await _show(tester, 'Saved', action: 'Undo');
    expect(_containerRect(tester).height, 48);
  });

  testWidgets('two lines are 68dp high', (tester) async {
    await _show(tester, 'The documents could not be refreshed.');
    expect(_containerRect(tester).height, 68);
  });
}
