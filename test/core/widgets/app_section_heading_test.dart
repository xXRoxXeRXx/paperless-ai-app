import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_section_heading.dart';

void main() {
  testWidgets('a section heading is a Material 3 list subheader: titleSmall '
      'in the primary colour, inset 16dp from the start', (tester) async {
    final theme = AppTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: AppSectionHeading('Tags'),
          ),
        ),
      ),
    );

    final textTheme = Theme.of(tester.element(find.text('Tags'))).textTheme;
    final style = tester.widget<Text>(find.text('Tags')).style;
    expect(style?.fontSize, textTheme.titleSmall?.fontSize);
    expect(style?.color, theme.colorScheme.primary);
    expect(tester.getTopLeft(find.text('Tags')).dx, 16);
  });
}
