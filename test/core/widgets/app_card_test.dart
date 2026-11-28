import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';

void main() {
  testWidgets(
    'renders as a flat Material 3 filled card on surfaceContainerHighest with '
    '12dp corners',
    (tester) async {
      final theme = AppTheme.light();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: AppCard(child: Text('Invoice'))),
        ),
      );

      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, theme.colorScheme.surfaceContainerHighest);
      expect(card.elevation, AppCardTokens.elevation);
      expect(card.margin, EdgeInsets.zero);
      expect(card.clipBehavior, Clip.antiAlias);
      expect(
        card.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(AppCardTokens.containerRadius),
          ),
        ),
      );
    },
  );

  testWidgets('uses secondaryContainer when selected and fires onTap', (
    tester,
  ) async {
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

    final card = tester.widget<Card>(find.byType(Card));
    expect(card.color, theme.colorScheme.secondaryContainer);
    await tester.tap(find.text('Invoice'));
    expect(tapped, isTrue);
  });
}
