import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_loading_indicator.dart';
import 'package:paperless_ai/core/widgets/app_state_view.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

Future<ColorScheme> _pump(WidgetTester tester, Widget view) async {
  final theme = AppTheme.light();
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: view),
    ),
  );
  return theme.colorScheme;
}

TextStyle? _style(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style;

void main() {
  testWidgets('an empty state shows a plain icon above a headline and a '
      'muted explanation, with no frame', (tester) async {
    final colors = await _pump(
      tester,
      const AppStateView(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        message: 'Add something first.',
      ),
    );
    final textTheme = Theme.of(tester.element(find.byType(AppStateView)))
        .textTheme;

    final icon = tester.widget<Icon>(find.byIcon(Icons.inbox_outlined));
    expect(icon.color, colors.onSurfaceVariant);
    expect(icon.size, 48);
    expect(
      _style(tester, 'Nothing here')?.fontSize,
      textTheme.headlineSmall?.fontSize,
    );
    expect(_style(tester, 'Nothing here')?.color, colors.onSurface);
    expect(
      _style(tester, 'Add something first.')?.fontSize,
      textTheme.bodyMedium?.fontSize,
    );
    expect(
      _style(tester, 'Add something first.')?.color,
      colors.onSurfaceVariant,
    );
  });

  testWidgets('a state that is not available says so in plain text, '
      'without a pill', (tester) async {
    final colors = await _pump(
      tester,
      const AppStateView(
        icon: Icons.forum_outlined,
        title: 'Archive Chat',
        badge: 'Not available',
        message: 'No permission.',
      ),
    );

    expect(find.text('Not available'), findsOneWidget);
    expect(_style(tester, 'Not available')?.color, colors.onSurfaceVariant);
  });

  testWidgets('a failure shows an error-coloured icon and offers a retry as '
      'a Material button', (tester) async {
    var retried = false;
    final colors = await _pump(
      tester,
      AppStateView.error(
        title: 'Could not load',
        message: 'Offline.',
        actionLabel: 'Try again',
        onAction: () => retried = true,
      ),
    );

    expect(
      tester.widget<Icon>(find.byIcon(Icons.error_outline)).color,
      colors.error,
    );
    expect(
      find.ancestor(
        of: find.text('Try again'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
  });

  testWidgets('loading shows a centred progress indicator', (tester) async {
    await _pump(tester, const AppStateView.loading());
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
  });
}
