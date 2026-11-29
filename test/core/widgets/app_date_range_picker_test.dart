import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_date_range_picker.dart';

void main() {
  testWidgets(
    'showAppDatePicker uses the injected now as today and clamps future '
    'initial dates',
    (tester) async {
      final now = DateTime(2025, 6, 15, 14, 30);
      DateTime? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showAppDatePicker(
                    context,
                    now: now,
                    initial: DateTime(2025, 6, 20),
                  );
                },
                child: const Text('Pick'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      expect(find.text('June 2025'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(picked, DateTime(2025, 6, 15));
    },
  );

  testWidgets(
    'showAppDateRangePicker uses the injected now as its upper bound and '
    'drops initial ranges ending after today',
    (tester) async {
      final now = DateTime(2025, 6, 15, 14, 30);
      DateTimeRange? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showAppDateRangePicker(
                    context,
                    now: now,
                    initial: DateTimeRange(
                      start: DateTime(2025, 6, 10),
                      end: DateTime(2025, 6, 20),
                    ),
                  );
                },
                child: const Text('Pick range'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick range'));
      await tester.pumpAndSettle();

      final dialog = tester.widget<DateRangePickerDialog>(
        find.byType(DateRangePickerDialog),
      );
      expect(dialog.lastDate, DateTime(2025, 6, 15));
      expect(dialog.currentDate, DateTime(2025, 6, 15));
      expect(dialog.initialDateRange, isNull);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
    },
  );
}
