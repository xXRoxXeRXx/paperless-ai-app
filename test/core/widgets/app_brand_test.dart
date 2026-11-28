import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';

void main() {
  testWidgets('the AI mark is a sparkle in the accent gradient that screen '
      'readers skip', (tester) async {
    final semantics = tester.ensureSemantics();
    final theme = AppTheme.light(AppAccent.ocean);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AppAiMark(size: 40))),
      ),
    );

    expect(tester.getSize(find.byType(AppAiMark)), const Size.square(40));
    final sparkle = tester.widget<Icon>(find.byIcon(Icons.auto_awesome));
    expect(sparkle.color, theme.colorScheme.onPrimary);
    final circle = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(AppAiMark),
        matching: find.byType(DecoratedBox),
      ),
    );
    final decoration = circle.decoration as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(
      decoration.gradient?.colors,
      containsAllInOrder([
        theme.colorScheme.primary,
        theme.colorScheme.tertiary,
      ]),
    );
    expect(
      find.ancestor(
        of: find.byWidget(circle),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('the wordmark names the app beside the logo in titleMedium '
      'on onSurface, on the Material 3 tracking', (tester) async {
    final theme = AppTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AppWordmark())),
      ),
    );

    expect(find.byType(AppBrandMark), findsOneWidget);
    final style = tester.widget<Text>(find.text('Paperless-AI')).style;
    final titleMedium = Theme.of(tester.element(find.byType(AppWordmark)))
        .textTheme
        .titleMedium;
    expect(style?.color, theme.colorScheme.onSurface);
    expect(style?.fontSize, titleMedium?.fontSize);
    expect(style?.letterSpacing, titleMedium?.letterSpacing);
  });
}
