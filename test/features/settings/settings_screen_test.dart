import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_shell.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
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

      await scrollTo(tester, find.bySemanticsLabel('Ocean'));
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

      await scrollTo(tester, find.bySemanticsLabel('Rose'));
      await tester.tap(find.bySemanticsLabel('Rose'));
      await tester.pumpAndSettle();

      expect(colors(tester).primary, const Color(0xFFFF6B8E));
      expect(colors(tester).secondary, const Color(0xFFFB923C));
    });

    testWidgets('accent names are translated to German', (tester) async {
      await pumpTestApp(tester, locale: const Locale('de'));
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.bySemanticsLabel('Smaragd'));
      expect(find.bySemanticsLabel('Ozean'), findsOneWidget);
      expect(find.text('Akzentfarbe'), findsOneWidget);
    });
  });

  group('appearance', () {
    testWidgets('the Settings tab offers theme mode, all five accents and '
        'the theme preview', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      for (final name in ['Iris', 'Ocean', 'Emerald', 'Amber', 'Rose']) {
        expect(find.bySemanticsLabel(name), findsOneWidget);
      }
      await scrollTo(tester, find.text('Preview theme'));
      await tester.tap(find.text('Preview theme'));
      await tester.pumpAndSettle();

      expect(find.text('Theme preview'), findsOneWidget);
    });
  });

  group('language', () {
    testWidgets('user can switch the app to German, and it stays German '
        'after a restart', (tester) async {
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(tester, preferences: preferences);
      await pump();
      await openSettings(tester);

      await tester.tap(find.text('Deutsch'));
      await tester.pumpAndSettle();
      expect(find.text('Einstellungen'), findsOneWidget);

      await restart(tester, pump);
      expect(find.text('Willkommen bei Paperless-AI'), findsOneWidget);
    });

    testWidgets('system language follows the device again', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await pumpTestApp(tester);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);

      await tester.tap(find.text('System language'));
      await tester.pumpAndSettle();
      expect(find.text('Einstellungen'), findsOneWidget);
    });
  });

  group('cache', () {
    const mb = 1024 * 1024;

    testWidgets('shows how much the cache holds', (tester) async {
      final cache = FakeAppCache()
        ..entries['thumb/1'] = Uint8List(3 * mb)
        ..entries['file/1'] = Uint8List(mb ~/ 2);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('3.5 MB'));
      expect(find.text('3.5 MB'), findsOneWidget);
    });

    testWidgets('clear now empties the cache', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(2 * mb);
      await pumpTestApp(tester, locale: const Locale('en'), cache: cache);
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      await tester.tap(find.text('Clear cache'));
      await tester.pumpAndSettle();

      expect(cache.clears, 1);
      expect(find.text('0 B'), findsOneWidget);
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
      expect(find.text('160 MB'), findsOneWidget);

      await tester.tap(find.byTooltip('Change cache limit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('100 MB'));
      await tester.pumpAndSettle();

      expect(cache.entries.keys, ['file/2']);
      expect(find.text('80 MB'), findsOneWidget);
    });

    testWidgets('sizes are written the German way', (tester) async {
      final cache = FakeAppCache()..entries['thumb/1'] = Uint8List(mb ~/ 2 * 3);
      await pumpTestApp(tester, locale: const Locale('de'), cache: cache);
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('1,5 MB'));
      expect(find.text('1,5 MB'), findsOneWidget);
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

    testWidgets('shows the Instance, its archive mode, version, user, what '
        'the key may do and the Libraries', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'read', 'chat'},
      );
      await startConnected(tester, instance: instance);
      await openSettings(tester);

      await scrollTo(tester, find.text('Instance & Capabilities'));
      expect(find.text(FakeInstance.baseUrl), findsOneWidget);
      expect(find.text('Built-in Archive'), findsOneWidget);
      expect(find.text('4.5.2'), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
      await scrollTo(tester, find.text('Read documents'));
      expect(find.text('Not allowed by the API Key'), findsOneWidget);
      await scrollTo(tester, find.text('Family'));
      expect(find.text('Household'), findsOneWidget);
      expect(find.text('Viewer'), findsOneWidget);
    });

    testWidgets('Companion Mode hides the Libraries', (tester) async {
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await startConnected(tester, instance: instance);
      await openSettings(tester);

      await scrollTo(tester, find.text('Check again'));
      expect(find.text('Companion Mode'), findsOneWidget);
      expect(find.text('Libraries'), findsNothing);
      expect(find.text('Household'), findsNothing);
    });

    testWidgets('checking again picks up a changed key', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      await startConnected(tester, instance: instance);
      await openSettings(tester);
      await scrollTo(tester, find.text('Check again'));
      expect(find.text('Not allowed by the API Key'), findsNWidgets(3));

      instance.keys[FakeInstance.validKey] = const FakeApiKey();
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();

      expect(find.text('Not allowed by the API Key'), findsNothing);
    });

    testWidgets('is translated to German', (tester) async {
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openTab(tester, 'Einstellungen');

      await scrollTo(tester, find.text('Erneut prüfen'));
      expect(find.text('Instanz & was sie erlaubt'), findsOneWidget);
      expect(find.textContaining('Funktionen'), findsNothing);
      expect(find.text('Companion-Modus'), findsOneWidget);
      expect(find.text('Was diese Instanz erlaubt'), findsOneWidget);
    });

    testWidgets('is hidden while disconnected', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await scrollTo(tester, find.text('Clear cache'));
      expect(find.text('Instance & Capabilities'), findsNothing);
      expect(find.text('Check again'), findsNothing);
      expect(find.text('Disconnect'), findsNothing);
    });

    testWidgets('disconnect wipes credentials, cache and chat history and '
        'returns to start', (tester) async {
      final store = FakeCredentialStore(fakeInstanceCredentials);
      final cache = FakeAppCache();
      final history = FakeChatHistoryStore()..records['c1'] = '{}';
      await startConnected(
        tester,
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
    testWidgets('shows version, source repository, licence and that the app '
        'is unofficial', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        appVersion: '1.2.3 (45)',
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Licence'));
      expect(find.text('1.2.3 (45)'), findsOneWidget);
      expect(
        find.text('https://github.com/xXRoxXeRXx/paperless-ai-app'),
        findsOneWidget,
      );
      expect(find.text('MIT License'), findsOneWidget);
      expect(
        find.textContaining('not made by the Paperless-AI project'),
        findsOneWidget,
      );
    });

    testWidgets('tapping the source repository copies its link', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await scrollTo(tester, find.text('Source code'));
      await tester.tap(find.text('Source code'));
      await tester.pumpAndSettle();

      expect(copied, 'https://github.com/xXRoxXeRXx/paperless-ai-app');
      expect(find.text('Link copied'), findsOneWidget);
    });

    testWidgets('the licence opens the licences of the app and the packages '
        'it uses', (tester) async {
      await pumpTestApp(tester, locale: const Locale('en'));
      await openSettings(tester);

      await scrollTo(tester, find.text('Licence'));
      await tester.tap(find.text('Licence'));
      await tester.pumpAndSettle();

      expect(find.byType(LicensePage), findsOneWidget);
    });

    testWidgets('is translated to German', (tester) async {
      await pumpTestApp(tester, locale: const Locale('de'));
      await tester.tap(find.byTooltip('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('Lizenz'));
      expect(find.text('Quellcode'), findsOneWidget);
      expect(
        find.textContaining('nicht vom Paperless-AI-Projekt'),
        findsOneWidget,
      );
    });
  });
}
