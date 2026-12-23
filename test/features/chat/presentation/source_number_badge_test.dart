import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/features/chat/presentation/chat_answer_text.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('the number of a Source is set in Roboto Medium in '
        '${brightness.name} mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(brightness, AppAccent.values.first),
          home: const Center(child: SourceNumberBadge(1)),
        ),
      );

      final style = tester.widget<Text>(find.text('1')).style!;
      expect(style.fontFamily, AppTypeTokens.family);
      expect(style.fontWeight, AppTypeTokens.emphasis);
    });
  }
}
