import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/app/router.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_screen.dart';
import 'package:paperless_ai/features/chat/presentation/chat_history_screen.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_overview_screen.dart';
import 'package:paperless_ai/features/metadata/presentation/metadata_screen.dart';
import 'package:paperless_ai/features/trash/presentation/trash_screen.dart';

import '../support/app_shell.dart';
import '../support/fake_credential_store.dart';
import '../support/fake_instance.dart';
import '../support/test_app.dart';

/// The app draws behind the system bars (enforced on Android 15+), so each
/// page has to keep its content clear of them itself.
const _screen = Size(400, 800);
const _systemBars = FakeViewPadding(top: 24, right: 40, bottom: 48);

Future<void> _pumpConnected(WidgetTester tester) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  instance: FakeInstance(calendarEnabled: true),
  store: FakeCredentialStore(fakeInstanceCredentials),
);

Future<void> _push(WidgetTester tester, String route) async {
  GoRouter.of(tester.element(overviewScreen)).push(route);
  await tester.pumpAndSettle();
}

void main() {
  for (final (route, screen) in [
    (AppRoutes.calendar, CalendarScreen),
    (AppRoutes.metadata, MetadataScreen),
    (AppRoutes.trash, TrashScreen),
    (AppRoutes.shareLinks, ShareLinksOverviewScreen),
    (AppRoutes.chatHistory, ChatHistoryScreen),
  ]) {
    testWidgets('$screen keeps its content clear of the system navigation '
        'bar', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = _screen
        ..padding = _systemBars
        ..viewPadding = _systemBars;
      addTearDown(tester.view.reset);
      await _pumpConnected(tester);
      await _push(tester, route);

      final scrollables = find.descendant(
        of: find.byType(screen),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
        ),
      );
      expect(scrollables, findsWidgets);
      for (final element in scrollables.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget));
        expect(
          rect.bottom,
          lessThanOrEqualTo(_screen.height - _systemBars.bottom),
        );
        expect(
          rect.right,
          lessThanOrEqualTo(_screen.width - _systemBars.right),
        );
      }
    });
  }

  for (final (brightness, icons) in [
    (Brightness.dark, Brightness.light),
    (Brightness.light, Brightness.dark),
  ]) {
    testWidgets('the navigation bar icons contrast with the ${brightness.name} '
        'theme', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await _pumpConnected(tester);
      expect(
        SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
        icons,
      );

      // A page whose app bar styles only the status bar.
      await _push(tester, AppRoutes.calendar);
      expect(
        SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
        icons,
      );
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, icons);
    });
  }
}
