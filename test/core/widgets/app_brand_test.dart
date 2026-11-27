import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';

void main() {
  testWidgets('the AI mark is a sparkle in the accent gradient that screen '
      'readers skip', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(AppAccent.ocean),
        home: const Scaffold(body: Center(child: AppAiMark(size: 40))),
      ),
    );

    expect(tester.getSize(find.byType(AppAiMark)), const Size.square(40));
    final sparkle = tester.widget<Icon>(find.byIcon(Icons.auto_awesome));
    expect(sparkle.color, AppAccent.ocean.light.onAccent);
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
        AppAccent.ocean.light.accent,
        AppAccent.ocean.light.accent2,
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
}
