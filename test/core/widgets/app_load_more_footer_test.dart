import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/paging/cursor_list_controller.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_load_more_footer.dart';
import 'package:paperless_ai/core/widgets/app_loading_indicator.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

void main() {
  late int loads;

  setUp(() => loads = 0);

  Future<void> pump(WidgetTester tester, CursorListState<int> state) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: AppLoadMoreFooter(
              state: state,
              errorMessage: (error) => 'Could not load: $error',
              onLoadMore: () => loads++,
            ),
          ),
        ),
      );

  testWidgets('coming into view loads the next page and shows it loading', (
    tester,
  ) async {
    await pump(tester, const CursorListState(items: [1], nextCursor: 'p2'));
    await tester.pump();

    expect(loads, 1);
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
  });

  testWidgets('a page already loading is not asked for again', (tester) async {
    await pump(
      tester,
      const CursorListState(items: [1], nextCursor: 'p2', isLoadingMore: true),
    );
    await tester.pump();

    expect(loads, 0);
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
  });

  testWidgets('a failed page says why and retries on request', (tester) async {
    await pump(
      tester,
      const CursorListState(items: [1], nextCursor: 'p2', loadMoreError: 'x'),
    );
    await tester.pump();
    expect(loads, 0);
    expect(find.text('Could not load: x'), findsOneWidget);

    await tester.tap(find.text('Try again'));

    expect(loads, 1);
  });
}
