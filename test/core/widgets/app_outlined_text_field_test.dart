import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';

void main() {
  testWidgets('a technical value is typed in Roboto Mono', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Material(
          child: AppOutlinedTextField(
            controller: TextEditingController(),
            label: 'URL',
            monospace: true,
          ),
        ),
      ),
    );

    expect(
      tester.widget<EditableText>(find.byType(EditableText)).style.fontFamily,
      'Roboto Mono',
    );
  });
}
