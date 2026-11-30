import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';

void main() {
  testWidgets('marks selected state and fires onTap', (tester) async {
    final semantics = tester.ensureSemantics();
    final theme = AppTheme.light();
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: AppCard(
            selected: true,
            onTap: () => tapped = true,
            child: const Text('Invoice'),
          ),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.byType(AppCard)),
      isSemantics(isSelected: true),
    );
    await tester.tap(find.text('Invoice'));
    expect(tapped, isTrue);
    semantics.dispose();
  });
}
