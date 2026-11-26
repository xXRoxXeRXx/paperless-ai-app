import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_frame.dart';
import 'package:paperless_ai/core/widgets/app_pill.dart';
import 'package:paperless_ai/core/widgets/app_state_view.dart';

Future<void> _pump(WidgetTester tester, Widget view) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: view),
  ),
);

Finder _framed(IconData icon) =>
    find.descendant(of: find.byType(AppFrame), matching: find.byIcon(icon));

void main() {
  final ink = InkPalette.light;

  testWidgets('an empty state sets its icon in a hairline circle above a '
      'title and a muted explanation', (tester) async {
    await _pump(
      tester,
      const AppStateView(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        message: 'Add something first.',
      ),
    );

    expect(_framed(Icons.inbox_outlined), findsOneWidget);
    expect(tester.widget<Icon>(_framed(Icons.inbox_outlined)).color, ink.muted);
    expect(find.text('Nothing here'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Add something first.')).style?.color,
      ink.muted,
    );
  });

  testWidgets('a state that is not available says so in a warning badge', (
    tester,
  ) async {
    await _pump(
      tester,
      const AppStateView(
        icon: Icons.forum_outlined,
        title: 'Archive Chat',
        badge: 'Not available',
        message: 'No permission.',
      ),
    );

    final pill = tester.widget<AppPill>(find.byType(AppPill));
    expect(pill.label, 'Not available');
    expect(pill.tone, AppPillTone.warning);
  });

  testWidgets('an AI greeting wears the AI mark', (tester) async {
    await _pump(
      tester,
      const AppStateView.ai(title: 'Ask your archive', message: 'Go ahead.'),
    );

    expect(find.byType(AppAiMark), findsOneWidget);
    expect(find.byType(AppFrame), findsNothing);
  });

  testWidgets('a failure frames a danger icon and offers a retry', (
    tester,
  ) async {
    var retried = false;
    await _pump(
      tester,
      AppStateView.error(
        title: 'Could not load',
        message: 'Offline.',
        actionLabel: 'Try again',
        onAction: () => retried = true,
      ),
    );

    expect(tester.widget<Icon>(_framed(Icons.error_outline)).color, ink.danger);
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
  });
}
