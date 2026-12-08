import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_tap_target.dart';

void main() {
  testWidgets('default AppTapTarget uses GestureDetector and fires callbacks', (
    tester,
  ) async {
    var tapped = false;
    var longPressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppTapTarget(
            onTap: () => tapped = true,
            onLongPress: () => longPressed = true,
            child: const Text('Target'),
          ),
        ),
      ),
    );

    expect(find.byType(GestureDetector), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);

    await tester.tap(find.text('Target'));
    expect(tapped, isTrue);

    await tester.longPress(find.text('Target'));
    expect(longPressed, isTrue);
  });

  testWidgets('AppTapTarget.ink uses InkWell with customBorder', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppTapTarget.ink(
            customBorder: const CircleBorder(),
            onTap: () => tapped = true,
            child: const SizedBox.square(dimension: 48, child: Text('Ink')),
          ),
        ),
      ),
    );

    final inkWell = tester.widget<InkWell>(find.byType(InkWell));
    expect(inkWell.customBorder, const CircleBorder());

    await tester.tap(find.text('Ink'));
    expect(tapped, isTrue);
  });
}
