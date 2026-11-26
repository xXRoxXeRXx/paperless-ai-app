import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';

Future<ColorScheme> _pumpCard(WidgetTester tester, AppCardTone tone) async {
  final theme = AppTheme.light();
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: AppCard(
          tone: tone,
          child: Builder(
            builder: (context) => Column(
              children: [
                const Icon(Icons.info_outline),
                Text('Styled', style: Theme.of(context).textTheme.titleLarge),
                const Text('Plain'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return theme.colorScheme;
}

Color? _textColor(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text)).text.style?.color;

void main() {
  final tones = {
    AppCardTone.primary: (ColorScheme c) =>
        (c.primaryContainer, c.onPrimaryContainer),
    AppCardTone.error: (ColorScheme c) =>
        (c.errorContainer, c.onErrorContainer),
  };

  for (final MapEntry(key: tone, value: colorsOf) in tones.entries) {
    testWidgets('a ${tone.name} card colors its surface and its content', (
      tester,
    ) async {
      final (surface, onSurface) = colorsOf(await _pumpCard(tester, tone));

      expect(tester.widget<Card>(find.byType(Card)).color, surface);
      expect(_textColor(tester, 'Styled'), onSurface);
      expect(_textColor(tester, 'Plain'), onSurface);
      expect(
        IconTheme.of(tester.element(find.byIcon(Icons.info_outline))).color,
        onSurface,
      );
    });
  }

  testWidgets('a plain card keeps the theme colors', (tester) async {
    final colors = await _pumpCard(tester, AppCardTone.surface);

    expect(tester.widget<Card>(find.byType(Card)).color, isNull);
    expect(_textColor(tester, 'Styled'), colors.onSurface);
  });

  testWidgets('a hero card keeps the regular, readable text colors', (
    tester,
  ) async {
    final colors = await _pumpCard(tester, AppCardTone.hero);

    expect(_textColor(tester, 'Styled'), colors.onSurface);
    expect(_textColor(tester, 'Plain'), colors.onSurface);
  });
}
