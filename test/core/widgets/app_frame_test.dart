import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_frame.dart';

Future<void> _pump(WidgetTester tester, Widget frame) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: frame)),
  ),
);

ShapeDecoration _decoration(WidgetTester tester, {bool foreground = false}) {
  final box = tester.widget<Container>(
    find.descendant(
      of: find.byType(AppFrame),
      matching: find.byType(Container),
    ),
  );
  return (foreground ? box.foregroundDecoration : box.decoration)
      as ShapeDecoration;
}

void main() {
  final ink = InkPalette.light;

  testWidgets('a frame sets its content on the Ink surface inside a '
      'hairline', (tester) async {
    await _pump(tester, const AppFrame(child: Text('Inside')));

    expect(find.text('Inside'), findsOneWidget);
    expect(_decoration(tester).color, ink.surface);
    final border = _decoration(tester, foreground: true).shape;
    expect(
      border,
      isA<RoundedRectangleBorder>()
          .having((b) => b.borderRadius, 'radius', AppRadii.large)
          .having(
            (b) => b.side,
            'side',
            BorderSide(color: ink.border, width: AppSizeTokens.hairline),
          ),
    );
  });

  testWidgets('a round frame takes its size, fill and border colour', (
    tester,
  ) async {
    await _pump(
      tester,
      AppFrame.circle(
        size: 40,
        color: ink.danger,
        borderColor: ink.borderStrong,
        child: const Text('1'),
      ),
    );

    expect(tester.getSize(find.byType(AppFrame)), const Size.square(40));
    expect(_decoration(tester).color, ink.danger);
    expect(
      _decoration(tester, foreground: true).shape,
      CircleBorder(
        side: BorderSide(
          color: ink.borderStrong,
          width: AppSizeTokens.hairline,
        ),
      ),
    );
  });
}
