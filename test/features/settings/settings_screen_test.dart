import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/app/router.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/logging/app_log.dart';
import 'package:paperless_ai/core/theme/accent_picker.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';

import '../../support/client_certificates.dart';
import '../../support/app_shell.dart';
import '../../support/fake_app_cache.dart';
import '../../support/fake_app_log_store.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_link_opener.dart';
import '../../support/fake_preference_store.dart';
import '../../support/fake_share_service.dart';
import '../../support/fake_store_review.dart';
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
        store: FakeCredentialStore(fakeInstanceCredentials),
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
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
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

    testWidgets('the app starts in the System accent, falling back to Iris '
        'when no OS dynamic seed is available', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(tester, locale: const Locale('en'));

      final expected = AppTheme.light(AppAccent.iris).colorScheme;
      expect(colors(tester).primary, expected.primary);
      expect(colors(tester).surfaceContainer, expected.surfaceContainer);
    });

    testWidgets('System accent tints the entire theme from the device '
        'dynamic seed colour', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      const seed = Color(0xFF007A5E);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        systemSeedColor: seed,
      );

      final expected = AppTheme.light(AppAccent.system, seed);
      expect(colors(tester).primary, expected.colorScheme.primary);
      expect(
        colors(tester).surfaceContainer,
        expected.colorScheme.surfaceContainer,
      );
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor,
        expected.scaffoldBackgroundColor,
      );
    });

    testWidgets('user can pick the Ocean accent, tinting the whole theme, '
        'and it stays after a restart', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final preferences = FakePreferenceStore();
      Future<void> pump() => pumpTestApp(
        tester,
        locale: const Locale('en'),
        preferences: preferences,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await pump();
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.bySemanticsLabel('Ocean'));
      await tester.pumpAndSettle();
      final ocean = AppTheme.light(AppAccent.ocean).colorScheme;
      expect(colors(tester).primary, ocean.primary);
      expect(colors(tester).secondary, ocean.secondary);
      expect(colors(tester).surfaceContainer, ocean.surfaceContainer);

      await restart(tester, pump);
      expect(colors(tester).primary, ocean.primary);
      expect(colors(tester).surfaceContainer, ocean.surfaceContainer);
    });

    testWidgets('the picked accent has its own dark colors', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);
      await openAppearance(tester);

      await tester.tap(find.bySemanticsLabel('Rose'));
      await tester.pumpAndSettle();

      final roseDark = AppTheme.dark(AppAccent.rose).colorScheme;
      expect(colors(tester).primary, roseDark.primary);
      expect(colors(tester).secondary, roseDark.secondary);
      expect(colors(tester).surface, roseDark.surface);
    });

    testWidgets('accent names are translated to German', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await tester.tap(find.byTooltip('Navigationsmenü öffnen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einstellungen'));
      await tester.pumpAndSettle();

      expect(find.text('System · System'), findsOneWidget);
      await openAppearance(tester, row: 'Darstellung');
      expect(
        find.descendant(
          of: find.byType(AccentPicker),
          matching: find.bySemanticsLabel('System'),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Ozean'), findsOneWidget);
      expect(find.bySemanticsLabel('Smaragd'), findsOneWidget);
      expect(find.text('Akzentfarbe'), findsOneWidget);
    });
  });

  group('appearance', () {
    testWidgets('Settings shows one Appearance row that sums up theme and '
        'accent', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System · System'), findsOneWidget);
      expect(find.text('Dark'), findsNothing);
      expect(find.bySemanticsLabel('Ocean'), findsNothing);
    });

    testWidgets('the Appearance row opens the sheet with theme mode and all '
        'seven accents, no theme preview, and its summary follows the '
        'choice', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);
      await openAppearance(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      for (final name in [
        'System',
        'Indigo',
        'Iris',
        'Ocean',
        'Emerald',
        'Amber',
        'Rose',
      ]) {
        expect(
          find.descendant(
            of: find.byType(AccentPicker),
            matching: find.bySemanticsLabel(name),
          ),
          findsOneWidget,
        );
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
    testWidgets('Settings has no section headings, no cache controls and no '
        'buttons, only groups of rows', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text('Licence'), findsOneWidget);
      expect(find.text('Clear cache'), findsNothing);
      expect(find.text('Cache limit'), findsNothing);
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

    testWidgets('Settings has no account row or Sign out and all rows lead '
        'with tonal circles', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text(FakeInstance.baseUrl), findsNothing);
      expect(find.text('Sign out'), findsNothing);
      expect(find.byType(CircleAvatar), findsNothing);

      final rows = tester.widgetList(find.byType(ListTile)).length;
      expect(rows, greaterThan(4));
      expect(_tonalCircles.evaluate().length, rows);
    });
  });

  group('language', () {
    testWidgets('the app follows the system language and Settings offers '
        'no language choice', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      tallScreen(tester);
      await pumpTestApp(
        tester,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await tester.tap(find.byTooltip('Navigationsmenü öffnen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einstellungen'));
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

  group('connection', () {
    Future<void> startConnected(
      WidgetTester tester, {
      FakeInstance? instance,
      FakeCredentialStore? store,
      FakeAppCache? cache,
      FakeChatHistoryStore? history,
      FakeAppLogStore? logs,
    }) => pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: store ?? FakeCredentialStore(fakeInstanceCredentials),
      cache: cache,
      history: history,
      logs: logs,
    );

    /// Opens the Instance page from the active account row in Accounts.
    Future<void> openInstance(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Accounts'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
    }

    testWidgets('the Instance page marks a local http Account as unencrypted', (
      tester,
    ) async {
      tallScreen(tester);
      await startConnected(
        tester,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(
              'http://192.168.1.5:8000',
              allowLocalHttp: true,
            ),
            apiKey: FakeInstance.validKey,
          ),
        ),
      );
      await openInstance(tester);

      expect(find.text('http://192.168.1.5:8000'), findsOneWidget);
      expect(find.text('Unencrypted (HTTP)'), findsOneWidget);
    });

    testWidgets('the Instance page has no unencrypted mark over HTTPS', (
      tester,
    ) async {
      tallScreen(tester);
      await startConnected(tester);
      await openInstance(tester);

      expect(find.text('Unencrypted (HTTP)'), findsNothing);
    });

    testWidgets('the Instance page names the Proxy Headers in use, never '
        'their values', (tester) async {
      tallScreen(tester);
      final instance = FakeInstance()
        ..proxyHeader = ('X-Proxy-Auth', 'Basic secret');
      await startConnected(
        tester,
        instance: instance,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
            proxyHeaders: ProxyHeaders.parse([
              ('X-Proxy-Auth', 'Basic secret'),
            ]),
          ),
        ),
      );
      await openInstance(tester);

      expect(find.text('Proxy headers'), findsOneWidget);
      expect(find.text('X-Proxy-Auth'), findsOneWidget);
      expect(find.textContaining('Basic secret'), findsNothing);
    });

    testWidgets('the Instance page shows the Client Certificate by subject '
        'and expiry only', (tester) async {
      tallScreen(tester);
      final certificate = (await tester.runAsync(testClientCertificate))!;
      await startConnected(
        tester,
        store: FakeCredentialStore(
          Credentials(
            url: InstanceUrl.parse(FakeInstance.baseUrl),
            apiKey: FakeInstance.validKey,
            clientCertificate: certificate,
          ),
        ),
      );
      await openInstance(tester);

      expect(find.text('Client certificate'), findsOneWidget);
      expect(
        find.textContaining('$testCertificateSubject · Valid until'),
        findsOneWidget,
      );
      expect(find.textContaining(testCertificatePassword), findsNothing);
    });

    testWidgets('the Instance page has no Proxy Headers row without them', (
      tester,
    ) async {
      tallScreen(tester);
      await startConnected(tester);
      await openInstance(tester);

      expect(find.text('Proxy headers'), findsNothing);
      expect(find.text('Client certificate'), findsNothing);
    });

    testWidgets(
      'the active account row opens the Instance page with account '
      'header, Sign out above instance details, capabilities and check again',
      (tester) async {
        tallScreen(tester);
        final instance = FakeInstance();
        instance.keys[FakeInstance.validKey] = const FakeApiKey(
          username: 'anna',
          displayName: 'Anna Schmidt',
          role: 'admin',
          scopes: {'read', 'chat'},
        );
        await startConnected(tester, instance: instance);
        await openInstance(tester);

        expect(find.widgetWithText(AppBar, 'Instance'), findsOneWidget);
        expect(find.text('Anna Schmidt'), findsOneWidget);
        expect(find.text('@anna'), findsOneWidget);
        expect(find.text('Administrator'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Sign out')).dy,
          greaterThan(tester.getTopLeft(find.text('Anna Schmidt')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Sign out')).dy,
          lessThan(tester.getTopLeft(find.text(FakeInstance.baseUrl)).dy),
        );
        final colors = Theme.of(tester.element(find.text('Sign out')))
            .colorScheme;
        expect(
          tester.widget<Icon>(find.byIcon(Icons.logout)).color,
          colors.onErrorContainer,
        );
        expect(find.text(FakeInstance.baseUrl), findsOneWidget);
        expect(find.text('Paperless-AI · Built-in Archive'), findsOneWidget);
        expect(find.text('4.8.0'), findsOneWidget);
        expect(find.text('Archive Chat'), findsOneWidget);
        expect(find.text('Document Chat'), findsOneWidget);
        expect(find.text('Uploads'), findsOneWidget);
        expect(find.text('Calendar'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);
        expect(find.text('Libraries'), findsOneWidget);
        expect(find.text('Check again'), findsOneWidget);
      },
    );

    testWidgets('the Instance page shows Companion Mode without Libraries', (
      tester,
    ) async {
      tallScreen(tester);
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await startConnected(tester, instance: instance);
      await openInstance(tester);

      expect(find.text('Paperless-AI · Companion Mode'), findsOneWidget);
      expect(find.text('Libraries'), findsNothing);
    });

    testWidgets('checking again picks up a changed key', (tester) async {
      tallScreen(tester);
      final instance = FakeInstance();
      await startConnected(tester, instance: instance);
      await openInstance(tester);
      expect(find.text('anna'), findsOneWidget);

      instance.keys[FakeInstance.validKey] = const FakeApiKey(username: 'ben');
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();

      expect(find.text('ben'), findsOneWidget);
      expect(find.text('anna'), findsNothing);
    });

    testWidgets('is translated to German', (tester) async {
      tallScreen(tester);
      final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        instance: instance,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await tester.tap(find.byTooltip('Konten'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Instanz'), findsOneWidget);
      expect(find.text('Abmelden'), findsOneWidget);
      expect(find.text('Trennen'), findsNothing);
      expect(find.text('Paperless-AI · Companion-Modus'), findsOneWidget);
      expect(find.text('Erneut prüfen'), findsOneWidget);
    });

    testWidgets('is hidden while disconnected', (tester) async {
      tallScreen(tester);
      await pumpTestApp(tester, locale: const Locale('en'));
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go(AppRoutes.settings);
      await tester.pumpAndSettle();

      expect(find.text('Instance'), findsNothing);
      expect(find.text('Sign out'), findsNothing);
    });

    testWidgets('sign out revokes the API Key on the Instance, wipes '
        'credentials, cache, chat history and logs and returns to start', (
      tester,
    ) async {
      final instance = FakeInstance();
      final store = FakeCredentialStore(fakeInstanceCredentials);
      final cache = FakeAppCache();
      final history = FakeChatHistoryStore()..records['c1'] = '{}';
      final logs = FakeAppLogStore([
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12),
          level: AppLogLevel.info,
          tag: 'app',
          message: 'started',
        ),
      ]);
      await startConnected(
        tester,
        instance: instance,
        store: store,
        cache: cache,
        history: history,
        logs: logs,
      );
      await openInstance(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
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
      expect(logs.entries, isEmpty);
      expect(logs.clears, 1);
      expect(find.text('Connect to an Instance'), findsOneWidget);
    });

    testWidgets('sign out while offline still wipes local state and returns '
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
      await openInstance(tester);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(store.stored, isNull);
      expect(cache.clears, 1);
      expect(history.records, isEmpty);
      expect(find.text('Connect to an Instance'), findsOneWidget);
    });

    testWidgets('sign out still returns to start when the Instance screen '
        'is gone before it ends', (tester) async {
      final revoke = Completer<void>();
      final instance = FakeInstance()
        ..holdRequest = (request) =>
            request.method == 'DELETE' && request.uri.path == '/api/auth/token'
            ? revoke.future
            : null;
      final store = FakeCredentialStore(fakeInstanceCredentials);
      await startConnected(tester, instance: instance, store: store);
      await openInstance(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
      await tester.pump();
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go(AppRoutes.home);
      await tester.pumpAndSettle();
      expect(find.text('Sign out'), findsNothing);

      revoke.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(store.stored, isNull);
      expect(find.text('Connect to an Instance'), findsOneWidget);
    });

    testWidgets('cancelling sign out keeps the connection', (tester) async {
      final store = FakeCredentialStore(fakeInstanceCredentials);
      await startConnected(tester, store: store);
      await openInstance(tester);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(store.stored, isNotNull);
      expect(find.text('Sign out'), findsOneWidget);
    });
  });

  group('about and logs', () {
    testWidgets('shows logs, report issue, source repository, licence and '
        'version footer at the bottom', (tester) async {
      tallScreen(tester);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        appVersion: '1.2.3 (45)',
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      expect(find.text('App logs'), findsOneWidget);
      expect(find.text('Report an issue'), findsOneWidget);
      expect(
        find.text('https://github.com/xXRoxXeRXx/paperless-ai-app'),
        findsOneWidget,
      );
      expect(find.text('MIT License'), findsOneWidget);
      expect(find.text('Paperless-AI · Version 1.2.3 (45)'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Paperless-AI · Version 1.2.3 (45)')).dy,
        greaterThan(tester.getTopLeft(find.text('Licence')).dy),
      );
      expect(find.text('Unofficial community client'), findsNothing);
    });

    testWidgets('tapping Report an issue opens GitHub issues/new with '
        'pre-filled environment details', (tester) async {
      final links = FakeLinkOpener();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        links: links,
        appVersion: '1.2.3 (45)',
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Report an issue'));
      await tester.tap(find.text('Report an issue'));
      await tester.pumpAndSettle();

      expect(links.opened, hasLength(1));
      final uri = links.opened.single;
      expect(uri.host, 'github.com');
      expect(uri.path, '/xXRoxXeRXx/paperless-ai-app/issues/new');
      expect(uri.queryParameters['body'], contains('App version: 1.2.3 (45)'));
      expect(
        uri.queryParameters['body'],
        contains('Paperless-AI version: 4.8.0'),
      );
    });

    testWidgets('tapping the source repository opens it in the browser', (
      tester,
    ) async {
      final links = FakeLinkOpener();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        links: links,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Source code'));
      await tester.tap(find.text('Source code'));
      await tester.pumpAndSettle();

      expect(links.opened, [
        Uri.parse('https://github.com/xXRoxXeRXx/paperless-ai-app'),
      ]);
    });

    testWidgets('Rate the app opens the store listing for a store install', (
      tester,
    ) async {
      final links = FakeLinkOpener();
      final storeReview = FakeStoreReview(storeInstall: true);
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        links: links,
        storeReview: storeReview,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Rate the app'));
      expect(find.text('Leave a review in the store'), findsOneWidget);
      await tester.tap(find.text('Rate the app'));
      await tester.pumpAndSettle();

      expect(storeReview.listingsOpened, 1);
      expect(links.opened, isEmpty);
    });

    testWidgets('Rate the app opens the GitHub repository without a store '
        'listing', (tester) async {
      final links = FakeLinkOpener();
      final storeReview = FakeStoreReview();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        links: links,
        storeReview: storeReview,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('Rate the app'));
      expect(find.text('Give feedback or a star on GitHub'), findsOneWidget);
      await tester.tap(find.text('Rate the app'));
      await tester.pumpAndSettle();

      expect(storeReview.listingsOpened, 0);
      expect(links.opened, [
        Uri.parse('https://github.com/xXRoxXeRXx/paperless-ai-app'),
      ]);
    });

    testWidgets('App logs screen filters, shares and clears entries', (
      tester,
    ) async {
      final logs = FakeAppLogStore([
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 0),
          level: AppLogLevel.info,
          tag: 'connection',
          message: 'Connected to Instance',
        ),
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 28, 12, 1),
          level: AppLogLevel.error,
          tag: 'instance',
          message: 'GET /api/documents failed',
        ),
      ]);
      final share = FakeShareService();
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        logs: logs,
        share: share,
        appVersion: '1.2.3 (45)',
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('App logs'));
      await tester.tap(find.text('App logs'));
      await tester.pumpAndSettle();

      expect(find.text('GET /api/documents failed'), findsOneWidget);
      expect(find.text('Connected to Instance'), findsOneWidget);
      // Newest entry appears above older entry.
      expect(
        tester.getTopLeft(find.text('GET /api/documents failed')).dy,
        lessThan(tester.getTopLeft(find.text('Connected to Instance')).dy),
      );

      // Filter to errors only.
      await tester.tap(find.text('Errors'));
      await tester.pumpAndSettle();
      expect(find.text('GET /api/documents failed'), findsOneWidget);
      expect(find.text('Connected to Instance'), findsNothing);

      // Share exports plain text file with diagnostic header.
      await tester.tap(find.byTooltip('Share logs'));
      await tester.pumpAndSettle();
      expect(share.shared, hasLength(1));
      final exported = utf8.decode(share.shared.single.bytes);
      expect(exported, contains('App version: 1.2.3 (45)'));
      expect(exported, contains('GET /api/documents failed'));

      // Clear empties the logs.
      await tester.tap(find.byTooltip('Clear logs'));
      await tester.pumpAndSettle();
      expect(logs.entries, isEmpty);
      expect(find.text('No logs yet'), findsOneWidget);
    });

    testWidgets('App logs screen shows an error state with retry when loading '
        'logs fails', (tester) async {
      final logs = FakeAppLogStore([
        AppLogEntry(
          timestamp: DateTime.utc(2026, 11, 29, 12, 0),
          level: AppLogLevel.info,
          tag: 'connection',
          message: 'Recovered entry',
        ),
      ])..readError = StateError('disk read failed');
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        logs: logs,
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await openSettings(tester);

      await scrollTo(tester, find.text('App logs'));
      await tester.tap(find.text('App logs'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load logs'), findsOneWidget);
      expect(find.text('No logs yet'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);

      logs.readError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Recovered entry'), findsOneWidget);
    });

    testWidgets('the licence opens the licences of the app and the packages '
        'it uses, with the notice that the app is unofficial', (tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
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
      await pumpTestApp(
        tester,
        locale: const Locale('de'),
        store: FakeCredentialStore(fakeInstanceCredentials),
      );
      await tester.tap(find.byTooltip('Navigationsmenü öffnen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einstellungen'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('Lizenz'));
      expect(find.text('App-Logs'), findsOneWidget);
      expect(find.text('Fehler melden'), findsOneWidget);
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
