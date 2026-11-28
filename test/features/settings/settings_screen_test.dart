import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_shell.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_link_opener.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

/// Scrolls Settings until [finder] is fully on screen.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200);
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Simulates an app restart: a fresh app on the same device stores.
Future<void> restart(WidgetTester tester, Future<void> Function() pump) async {
  await tester.pumpWidget(const SizedBox());
  await pump();
}

/// Makes the screen tall enough to build every row of Settings at once.
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Opens the appearance sheet from the Appearance row of Settings.
Future<void> openAppearance(
  WidgetTester tester, {
  String row = 'Appearance',
}) async {
  await scrollTo(tester, find.text(row));
  await tester.tap(find.text(row));
  await tester.pumpAndSettle();
}

/// The tonal circles behind the leading icons of list rows.
final _tonalCircles = find.byWidgetPredicate(
  (w) =>
      w is DecoratedBox &&
      w.decoration is BoxDecoration &&
      (w.decoration as BoxDecoration).shape == BoxShape.circle,
);

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  group('theme', () {
    testWidgets('user can switch the app to dark mode, and it stays dark '
        'after a restart', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(_brightness(tester), Brightness.dark);

      await restart(tester, pump);
      expect(_brightness(tester), Brightness.dark);
    });

    testWidgets('user can force light mode on a dark device', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      expect(_brightness(tester), Brightness.light);
    });
  });

  group('accent', () {
    ColorScheme colors(WidgetTester tester) =>
        Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme;

    testWidgets('the app starts in the Iris accent', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));

      expect(colors(tester).primary, const Color(0xFF5B3FF3));
    });

    testWidgets('user can pick the Ocean accent, and it stays after a '
        'restart', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.bySemanticsLabel('Ocean'));
      await tester.pumpAndSettle();
      expect(colors(tester).primary, const Color(0xFF1D5FE0));
      expect(colors(tester).secondary, const Color(0xFF06B6D4));

      await restart(tester, pump);
      expect(colors(tester).primary, const Color(0xFF1D5FE0));
    });

    testWidgets('the picked accent has its own dark colors', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.bySemanticsLabel('Rose'));
      await tester.pumpAndSettle();

      expect(colors(tester).primary, const Color(0xFFFF6B8E));
      expect(colors(tester).secondary, const Color(0xFFFB923C));
    });

    testWidgets('accent names are translated to German', (tester) async {
      await pumpTestApp(tester, locale: const Locale('de'));
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      expect(find.text('System · Iris'), findsOneWidget);
      await openAppearance(tester, row: 'Darstellung');
      expect(find.bySemanticsLabel('Ozean'), findsOneWidget);
      expect(find.bySemanticsLabel('Smaragd'), findsOneWidget);
      expect(find.text('Akzentfarbe'), findsOneWidget);
    });
  });

  group('appearance', () {
    testWidgets('Settings shows one Appearance row that sums up theme and '
        'accent', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System · Iris'), findsOneWidget);
      expect(find.text('Dark'), findsNothing);
      expect(find.bySemanticsLabel('Ocean'), findsNothing);
    });

    testWidgets('the Appearance row opens the sheet with theme mode and all '
        'five accents, no theme preview, and its summary follows the '
        'choice', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);
      await openAppearance(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      for (final name in ['Iris', 'Ocean', 'Emerald', 'Amber', 'Rose']) {
        expect(find.bySemanticsLabel(name), findsOneWidget);
      }
      expect(find.text('Preview theme'), findsNothing);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Ocean'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Dark · Ocean'), findsOneWidget);
    });
  });

  group('layout', () {
    testWidgets('Settings has no section headings and no buttons, only '
        'groups of rows', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text('Licence'), findsOneWidget);
      for (final heading in [
        'Storage',
        'About',
        'App lock',
        'Instance & Capabilities',
        'What this Instance allows',
        'Libraries',
      ]) {
        expect(find.text(heading), findsNothing, reason: heading);
      }
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('every row leads with an icon in a tonal circle, Disconnect '
        'in the error tone', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      // Every row builds one ListTile, also the switch row.
      final rows = tester.widgetList(find.byType(ListTile)).length;
      expect(rows, greaterThan(5));
      expect(_tonalCircles.evaluate().length, rows);
      final colors = Theme.of(tester.element(find.text('Disconnect')))
          .colorScheme;
      expect(
        tester.widget<Icon>(find.byIcon(Icons.link_off)).color,
        colors.onErrorContainer,
      );
    });
  });

  group('language', () {
    testWidgets('the app follows the system language and Settings offers '
        'no language choice', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      tallScreen(tester);
      await pumpTestApp(tester);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      expect(find.text('Lizenz'), findsOneWidget);
      for (final option in ['Sprache', 'Systemsprache', 'Deutsch', 'English']) {
        expect(find.text(option), findsNothing);
      }
    });

    testWidgets('a language picked in an earlier version is ignored', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final preferences = FakePreferenceStore()..values['language'] = 'english';
      await pumpTestApp(tester, preferences: preferences);

      expect(find.text('Willkommen bei Paperless-AI'), findsOneWidget);
    });
  });

  group('cache', () {
    const mb = 1024 * 1024;

    testWidgets('the Clear cache row shows how much the cache holds', (
      tester,
    ) async {
      final cache = FakeAppCache()
        ..entries['thumb/1'] = Uint8List(3 * mb)
        ..entries['file/1'] = Uint8List(mb ~/ 2);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      expect(find.text('3.5 MB used'), findsOneWidget);
      expect(find.text('Cache size'), findsNothing);
    });

    testWidgets('clear cache empties the cache', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(2 * mb);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      await tester.tap(find.text('Clear cache'));
      await tester.pumpAndSettle();

      expect(cache.clears, 1);
      expect(find.text('0 B used'), findsOneWidget);
    });

    testWidgets('a picked limit is shown and kept after a restart', (
      tester,
    ) async {
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
      );
      await pump();
      await openSettings(tester);
      await scrollTo(tester, find.text('Cache limit'));
      expect(find.text('500 MB'), findsOneWidget);

      await tester.tap(find.byTooltip('Change cache limit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 GB'));
      await tester.pumpAndSettle();
      expect(find.text('1 GB'), findsOneWidget);

      await restart(tester, pump);
      await openSettings(tester);
      await scrollTo(tester, find.text('Cache limit'));
      expect(find.text('1 GB'), findsOneWidget);
    });

    testWidgets('lowering the limit trims the cache right away', (
      tester,
    ) async {
      final cache = FakeAppCache()
        ..entries['file/1'] = Uint8List(80 * mb)
        ..entries['file/2'] = Uint8List(80 * mb);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);
      await scrollTo(tester, find.text('Cache limit'));
      expect(find.text('160 MB used'), findsOneWidget);

      await tester.tap(find.byTooltip('Change cache limit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('100 MB'));
      await tester.pumpAndSettle();

      expect(cache.entries.keys, ['file/2']);
      expect(find.text('80 MB used'), findsOneWidget);
    });

    testWidgets('sizes are written the German way', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(mb ~/ 2 * 3);
      await pumpTestApp(tester, locale: const Locale('de'), cache: cache);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('1,5 MB belegt'));
      expect(find.text('1,5 MB belegt'), findsOneWidget);
    });
  });

  group('connection', () {
    Future<void> startConnected(
      WidgetTester tester, {
      FakeInstance? instance,
      FakeCredentialStore? store,
      FakeAppCache? cache,
      FakeChatHistoryStore? history,
    }) => pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: store ?? FakeCredentialStore(fakeInstanceCredentials),
      cache: cache,
      history: history,
    );

    /// Opens the Instance page from its row in Settings.
    Future<void> openInstance(WidgetTester tester) async {
      await scrollTo(tester, find.text(FakeInstance.baseUrl));
      await tester.tap(find.text(FakeInstance.baseUrl));
      await tester.pumpAndSettle();
    }

    testWidgets('Settings shows one Instance row with its address and user', (
      tester,
    ) async {
      await startConnected(tester);
      await openSettings(tester);

      await scrollTo(tester, find.text(FakeInstance.baseUrl));
      expect(find.text('Instance'), findsOneWidget);
      expect(find.textContaining('anna'), findsOneWidget);
      expect(find.text('Built-in Archive'), findsNothing);
      expect(find.text('Check again'), findsNothing);
    });

    testWidgets('the Instance row opens the Instance page with address, '
        'archive mode, version, user and check again, but neither what '
        'the key may do nor the Libraries', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'read', 'chat'},
      );
      await startConnected(tester, instance: instance);
      await openSettings(tester);
      await openInstance(tester);

      expect(find.widgetWithText(AppBar, 'Instance'), findsOneWidget);
      expect(find.text(FakeInstance.baseUrl), findsOneWidget);
      expect(find.text('Built-in Archive'), findsOneWidget);
      expect(find.text('4.8.0'), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
      expect(find.text('Check again'), findsOneWidget);
      expect(_tonalCircles, findsNWidgets(5));
      expect(find.text('Read documents'), findsNothing);
      expect(find.text('Not allowed by the API Key'), findsNothing);
      expect(find.text('What this Instance allows'), findsNothing);
      expect(find.text('Libraries'), findsNothing);
      expect(find.text('Family'), findsNothing);
      expect(find.text('Household'), findsNothing);
    });

    testWidgets('the Instance page shows Companion Mode', (tester) async {
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await startConnected(tester, instance: instance);
      await openSettings(tester);
      await openInstance(tester);

      expect(find.text('Companion Mode'), findsOneWidget);
    });

    testWidgets('checking again picks up a changed key', (tester) async {
      final instance = FakeInstance();
      await startConnected(tester, instance: instance);
      await openSettings(tester);
      await openInstance(tester);
      expect(find.text('anna'), findsOneWidget);

      instance.keys[FakeInstance.validKey] = const FakeApiKey(username: 'ben');
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();

      expect(find.text('ben'), findsOneWidget);
      expect(find.text('anna'), findsNothing);
    });

    testWidgets('is translated to German', (tester) async {
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Trennen'));
      expect(find.text('Instanz & was sie erlaubt'), findsNothing);
      await openInstance(tester);

      expect(find.widgetWithText(AppBar, 'Instanz'), findsOneWidget);
      expect(find.text('Companion-Modus'), findsOneWidget);
      expect(find.text('Erneut prüfen'), findsOneWidget);
      expect(find.text('Was diese Instanz erlaubt'), findsNothing);
    });

    testWidgets('is hidden while disconnected', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      expect(find.text('Instance'), findsNothing);
      expect(find.text('Disconnect'), findsNothing);
    });

    testWidgets('disconnect revokes the API Key on the Instance, wipes '
        'credentials, cache and chat history and returns to start', (
      tester,
    ) async {
      final instance = FakeInstance();
      final store = FakeCredentialStore(fakeInstanceCredentials);
      final cache = FakeAppCache();
      final history = FakeChatHistoryStore()..records['c1'] = '{}';
      await startConnected(
        tester,
        instance: instance,
        store: store,
        cache: cache,
        history: history,
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Disconnect'));
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
      await tester.pumpAndSettle();

      expect(
        instance.requests.any(
          (r) => r.method == 'DELETE' && r.uri.path == '/api/auth/token',
        ),
        isTrue,
      );
      expect(instance.keys.containsKey(FakeInstance.validKey), isFalse);
      expect(store.stored, isNull);
      expect(cache.clears, 1);
      expect(history.records, isEmpty);
      expect(find.text('Connect to an Instance'), findsOneWidget);
    });

    testWidgets('disconnect while offline still wipes local state and returns '
        'to start', (tester) async {
      final instance = FakeInstance();
      final store = FakeCredentialStore(fakeInstanceCredentials);
      final cache = FakeAppCache();
      final history = FakeChatHistoryStore()..records['c1'] = '{}';
      await startConnected(
        tester,
        instance: instance,
        store: store,
        cache: cache,
        history: history,
      );
      await openSettings(tester);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await scrollTo(tester, find.text('Disconnect'));
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Disconnect'));
      await tester.pumpAndSettle();

      expect(store.stored, isNull);
      expect(cache.clears, 1);
      expect(history.records, isEmpty);
      expect(find.text('Connect to an Instance'), findsOneWidget);
    });

    testWidgets('cancelling the disconnect keeps the connection', (
      tester,
    ) async {
      final store = FakeCredentialStore(fakeInstanceCredentials);
      await startConnected(tester, store: store);
      await openSettings(tester);

      await scrollTo(tester, find.text('Disconnect'));
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(store.stored, isNotNull);
      expect(find.text('Disconnect'), findsOneWidget);
    });
  });

  group('about', () {
    testWidgets('shows version, source repository and licence, without the '
        'unofficial notice', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        appVersion: '1.2.3 (45)',
      );
      await openSettings(tester);

      expect(find.text('1.2.3 (45)'), findsOneWidget);
      expect(
        find.text('https://github.com/xXRoxXeRXx/paperless-ai-app'),
        findsOneWidget,
      );
      expect(find.text('MIT License'), findsOneWidget);
      expect(find.text('Unofficial community client'), findsNothing);
      expect(
        find.textContaining('not made by the Paperless-AI project'),
        findsNothing,
      );
    });

    testWidgets('tapping the source repository opens it in the browser', (
      tester,
    ) async {
      final links = FakeLinkOpener();
      await pumpTestApp(tester, locale: const Locale('en'), links: links);
      await openSettings(tester);

      await scrollTo(tester, find.text('Source code'));
      expect(find.byIcon(Icons.open_in_new), findsOneWidget);
      await tester.tap(find.text('Source code'));
      await tester.pumpAndSettle();

      expect(links.opened, [
        Uri.parse('https://github.com/xXRoxXeRXx/paperless-ai-app'),
      ]);
    });

    testWidgets('the licence opens the licences of the app and the packages '
        'it uses, with the notice that the app is unofficial', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await scrollTo(tester, find.text('Licence'));
      await tester.tap(find.text('Licence'));
      await tester.pumpAndSettle();

      expect(find.byType(LicensePage), findsOneWidget);
      expect(
        find.textContaining('not made by the Paperless-AI project'),
        findsOneWidget,
      );
    });

    testWidgets('is translated to German', (tester) async {
      await pumpTestApp(tester, locale: const Locale('de'));
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('Lizenz'));
      expect(find.text('Quellcode'), findsOneWidget);
      await tester.tap(find.text('Lizenz'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('nicht vom Paperless-AI-Projekt'),
        findsOneWidget,
      );
    });
  });
}
