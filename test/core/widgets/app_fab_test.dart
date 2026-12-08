import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_fab.dart';

void main() {
  testWidgets('AppFab renders icon, tooltip and fires onPressed', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          floatingActionButton: AppFab(
            icon: Icons.add,
            tooltip: 'Add item',
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byTooltip('Add item'), findsOneWidget);

    await tester.tap(find.byType(AppFab));
    expect(pressed, isTrue);
  });

  testWidgets('AppFab.menuItem renders flat stadium pill with icon and label', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppFab.menuItem(
            icon: Icons.upload_file_outlined,
            label: 'Upload file',
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    final fab = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(fab.elevation, 0);
    expect(fab.shape, const StadiumBorder());
    expect(fab.heroTag, isNull);
    expect(find.byIcon(Icons.upload_file_outlined), findsOneWidget);
    expect(find.text('Upload file'), findsOneWidget);

    await tester.tap(find.text('Upload file'));
    expect(pressed, isTrue);
  });
}
