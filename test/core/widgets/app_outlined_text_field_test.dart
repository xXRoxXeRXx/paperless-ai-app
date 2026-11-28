import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';

Future<InputDecoration> _decoration(
  WidgetTester tester,
  AppOutlinedTextField field,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Material(child: field),
    ),
  );
  return tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration;
}

void main() {
  testWidgets('is a Material 3 outlined text field: unfilled, outlined in '
      'the outline role, primary when focused', (tester) async {
    final decoration = await _decoration(
      tester,
      AppOutlinedTextField(controller: TextEditingController(), label: 'URL'),
    );
    final colors = AppTheme.light().colorScheme;

    expect(decoration.filled, isFalse);
    expect(decoration.enabledBorder?.borderSide.color, colors.outline);
    expect(decoration.focusedBorder?.borderSide.color, colors.primary);
    expect(decoration.focusedBorder?.borderSide.width, 2);
    expect(decoration.errorBorder?.borderSide.color, colors.error);
  });

  testWidgets('a technical value is typed in Roboto Mono', (tester) async {
    await _decoration(
      tester,
      AppOutlinedTextField(
        controller: TextEditingController(),
        label: 'URL',
        monospace: true,
      ),
    );

    expect(
      tester.widget<EditableText>(find.byType(EditableText)).style.fontFamily,
      'Roboto Mono',
    );
  });
}
