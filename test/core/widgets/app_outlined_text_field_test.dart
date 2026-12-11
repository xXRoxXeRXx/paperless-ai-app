import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_outlined_text_field.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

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

  testWidgets('screen readers hear the label as the name of the field, also '
      'of a hidden password', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        // For the password's show/hide tooltip.
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Material(
          child: Column(
            children: [
              AppOutlinedTextField(
                controller: TextEditingController(),
                label: 'Username',
              ),
              AppOutlinedTextField(
                controller: TextEditingController(),
                label: 'Password',
                obscureText: true,
              ),
            ],
          ),
        ),
      ),
    );

    final fields = find.byType(EditableText);
    expect(tester.getSemantics(fields.first).label, 'Username');
    expect(tester.getSemantics(fields.last).label, 'Password');
    expect(tester.getSemantics(fields.last).flagsCollection.isObscured, isTrue);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });
}
