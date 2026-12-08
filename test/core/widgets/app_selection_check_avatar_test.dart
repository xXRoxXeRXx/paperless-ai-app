import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_selection_check_avatar.dart';

void main() {
  testWidgets('renders 40dp primary check avatar inside leadingImage box', (
    tester,
  ) async {
    final theme = AppTheme.light();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(body: Center(child: AppSelectionCheckAvatar())),
      ),
    );

    expect(
      tester.getSize(find.byType(AppSelectionCheckAvatar)),
      const Size.square(AppListTokens.leadingImage),
    );
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.radius, AppListTokens.leadingAvatar / 2);
    expect(avatar.backgroundColor, theme.colorScheme.primary);
    expect(avatar.foregroundColor, theme.colorScheme.onPrimary);
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('renders bare avatar when boxSize is null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Center(child: AppSelectionCheckAvatar(boxSize: null)),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(AppSelectionCheckAvatar)),
      const Size.square(AppListTokens.leadingAvatar),
    );
  });
}
