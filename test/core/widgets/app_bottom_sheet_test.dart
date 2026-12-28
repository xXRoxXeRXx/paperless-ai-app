import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_bottom_sheet.dart';
import 'package:paperless_ai/core/widgets/app_sheet_layout.dart';

/// Logical screen height and keyboard height of the simulated phone.
const _screenHeight = 800.0;
const _keyboardHeight = 300.0;

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(400, _screenHeight);
  addTearDown(tester.view.reset);
  late BuildContext hostContext;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) {
          hostContext = context;
          return const Scaffold();
        },
      ),
    ),
  );
  return hostContext;
}

/// Shows the keyboard over the bottom of the screen.
Future<void> _openKeyboard(WidgetTester tester) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboardHeight);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bottom action of an AppSheetLayout stays above the '
      'keyboard', (tester) async {
    final context = await _pumpHost(tester);
    showAppBottomSheet<void>(
      context,
      builder: (context, scroll) => AppSheetLayout(
        title: 'Filter',
        scroll: scroll,
        actions: [FilledButton(onPressed: () {}, child: const Text('Done'))],
        children: [
          const TextField(),
          for (var i = 0; i < 30; i++) ListTile(title: Text('Row $i')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await _openKeyboard(tester);

    final done = tester.getRect(find.text('Done'));
    expect(done.bottom, lessThanOrEqualTo(_screenHeight - _keyboardHeight));
    expect(find.text('Done').hitTestable(), findsOneWidget);
  });

  testWidgets('sheet content ends above the system navigation bar', (
    tester,
  ) async {
    const navigationBar = 48.0;
    final context = await _pumpHost(tester);
    tester.view
      ..padding = const FakeViewPadding(bottom: navigationBar)
      ..viewPadding = const FakeViewPadding(bottom: navigationBar);
    showAppBottomSheet<void>(
      context,
      builder: (context, scroll) => AppSheetLayout(
        title: 'Filter',
        scroll: scroll,
        children: [
          for (var i = 0; i < 30; i++) ListTile(title: Text('Row $i')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byType(ListView)).bottom,
      lessThanOrEqualTo(_screenHeight - navigationBar),
    );
  });

  testWidgets('the content of a compact sheet stays above the keyboard', (
    tester,
  ) async {
    final context = await _pumpHost(tester);
    showCompactAppBottomSheet(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TextField(),
          FilledButton(onPressed: () {}, child: const Text('Save')),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await _openKeyboard(tester);

    final save = tester.getRect(find.text('Save'));
    expect(save.bottom, lessThanOrEqualTo(_screenHeight - _keyboardHeight));
    expect(find.text('Save').hitTestable(), findsOneWidget);
  });
}
