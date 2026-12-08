import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';

void main() {
  testWidgets('centered AppSearchField rejects leading or trailing slots', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    expect(
      () => AppSearchField(
        controller: controller,
        hint: 'Search',
        clearTooltip: 'Clear',
        textAlign: TextAlign.center,
        leading: const Icon(Icons.menu),
      ),
      throwsAssertionError,
    );

    expect(
      () => AppSearchField(
        controller: controller,
        hint: 'Search',
        clearTooltip: 'Clear',
        textAlign: TextAlign.center,
        trailing: const [Icon(Icons.tune)],
      ),
      throwsAssertionError,
    );
  });

  testWidgets('centered AppSearchField renders without leading or trailing', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppSearchField(
            controller: controller,
            hint: 'Search',
            clearTooltip: 'Clear',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );

    expect(find.text('Search'), findsOneWidget);
  });
}
