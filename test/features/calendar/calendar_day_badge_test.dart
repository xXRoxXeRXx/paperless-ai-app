import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_event_item.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('month and day fit the badge at a larger text size in '
        '${brightness.name} mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(brightness, AppAccent.values.first),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Center(child: CalendarDayBadge(day: DateTime(2026, 9, 28))),
          ),
        ),
      );

      // An overflowing Column would report an exception.
      expect(tester.takeException(), isNull);
      for (final text in ['Sep', '28']) {
        expect(
          tester.widget<Text>(find.text(text)).style!.height,
          AppTypeTokens.dayBadgeLineHeight,
        );
      }
    });
  }
}
