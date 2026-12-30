import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_loading_indicator.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget indicator, {
  bool still = false,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    home: Scaffold(body: Center(child: indicator)),
  ),
);

void main() {
  testWidgets('on its own it is 48dp and screen readers hear that something '
      'is loading', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const AppLoadingIndicator());

    expect(tester.getSize(find.byType(LoadingIndicator)), const Size(48, 48));
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('leading a row it fills 24dp of the 40dp tonal icon and leaves '
      'the wording to the row', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const AppLoadingIndicator.leading());

    expect(
      tester.getSize(find.byType(AppLoadingIndicator)),
      const Size(40, 40),
    );
    expect(tester.getSize(find.byType(LoadingIndicator)), const Size(24, 24));
    expect(find.bySemanticsLabel('Loading'), findsNothing);
    semantics.dispose();
  });

  testWidgets('it keeps morphing, but holds still when the device asks for '
      'less motion', (tester) async {
    await _pump(tester, const AppLoadingIndicator());
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);

    await _pump(tester, const AppLoadingIndicator(), still: true);
    // Would time out if the shape went on.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.byType(LoadingIndicator), findsOneWidget);
  });
}
