import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart'
    show capabilitiesProvider;
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_screen.dart';
import 'package:paperless_ai/features/chat/presentation/archive_chat_screen.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_overview_screen.dart';
import 'package:paperless_ai/features/home/presentation/recent_chats.dart';
import 'package:paperless_ai/features/home/presentation/recent_documents.dart';
import 'package:paperless_ai/features/metadata/presentation/metadata_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/host_routing_adapter.dart';
import '../../support/test_app.dart';

final _aiAccount = Account(
  id: 'ai',
  credentials: Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  ),
  username: FakeInstance.validUsername,
);

final _ngxAccount = Account(
  id: 'ngx',
  credentials: Credentials(
    url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
    apiKey: FakeNgxInstance.validToken,
    instanceType: InstanceType.paperlessNgx,
  ),
  username: FakeNgxInstance.validUsername,
  displayName: 'Casey Jones',
);

/// Both Accounts on the device, [active] the one in use.
FakeCredentialStore _store(String active) => FakeCredentialStore()
  ..accounts = AccountList(
    accounts: [_aiAccount, _ngxAccount],
    activeId: active,
  );

Future<void> _pump(
  WidgetTester tester, {
  String active = 'ngx',
  FakeNgxInstance? ngx,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  httpAdapter: HostRoutingAdapter({
    Uri.parse(FakeInstance.baseUrl).host: FakeInstance(),
    Uri.parse(FakeNgxInstance.baseUrl).host: ngx ?? FakeNgxInstance(),
  }),
  store: _store(active),
);

Future<void> _openAccounts(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Accounts'));
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(NavigationBar)));

void main() {
  testWidgets('Paperless-ngx without AI shows Overview, Documents and '
      'Share links', (tester) async {
    await _pump(tester);

    expect(overviewScreen, findsOneWidget);
    for (final tab in ['Overview', 'Documents', 'Share links']) {
      expect(appShellTab(tab), findsOneWidget);
    }
    expect(appShellTab('Chat'), findsNothing);
    expect(appShellTab('Calendar'), findsNothing);
    expect(appShellTab('Metadata'), findsNothing);

    await openTab(tester, 'Share links');
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 2);
    expect(bar.destinations, hasLength(3));
  });

  group('with AI switched on, Paperless-ngx', () {
    FakeNgxInstance withAi() =>
        FakeNgxInstance()..uiSettings = {'ai_enabled': true};

    testWidgets('shows Chat in the third place, before Share links', (
      tester,
    ) async {
      await _pump(tester, ngx: withAi());

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations, hasLength(4));
      for (final tab in ['Overview', 'Documents', 'Chat', 'Share links']) {
        expect(appShellTab(tab), findsOneWidget);
      }

      await openTab(tester, 'Chat');
      expect(find.byType(ArchiveChatScreen), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
    });

    testWidgets('shows the recent chats on the Overview', (tester) async {
      await _pump(tester, ngx: withAi());
      expect(find.byType(RecentChats), findsOneWidget);
    });

    Future<void> recheck(WidgetTester tester) async {
      unawaited(
        _container(tester)
            .read(capabilitiesProvider.notifier)
            .recheck()
            .catchError((_) {}),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('keeps the Chat tab when detection fails', (tester) async {
      final ngx = withAi();
      await _pump(tester, ngx: ngx);
      await openTab(tester, 'Chat');

      ngx.networkFailure = FakeNetworkFailure.timeout;
      await recheck(tester);

      expect(find.byType(ArchiveChatScreen), findsOneWidget);
      await openTab(tester, 'Overview');
      expect(appShellTab('Chat'), findsOneWidget);
    });

    testWidgets('shows Chat from the start once it was available, also '
        'offline', (tester) async {
      final ngx = withAi()..networkFailure = FakeNetworkFailure.unreachable;
      final account = _ngxAccount.withSession(
        _ngxAccount.credentials,
        username: _ngxAccount.username,
        displayName: _ngxAccount.displayName,
        hasChat: true,
      );
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        httpAdapter: ngx,
        store: FakeCredentialStore()
          ..accounts = AccountList(accounts: [account], activeId: 'ngx'),
      );
      expect(appShellTab('Chat'), findsOneWidget);
    });

    testWidgets('keeps the open Chat tab, saying why, until it is left when '
        'AI is switched off', (tester) async {
      final ngx = withAi();
      await _pump(tester, ngx: ngx);
      await openTab(tester, 'Chat');

      ngx.uiSettings = {'ai_enabled': false};
      await recheck(tester);
      expect(find.byType(ArchiveChatScreen), findsOneWidget);
      expect(
        find.text('Chat is switched off on this Instance.'),
        findsOneWidget,
      );

      // Chat kept its place before Share links while it was open.
      final kept = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(kept.selectedIndex, 2);

      await openTab(tester, 'Overview');
      expect(appShellTab('Chat'), findsNothing);
      expect(appShellTab('Share links'), findsOneWidget);
    });

    testWidgets('does the same in the navigation rail of a wide screen', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);
      AppNavigationRail rail() => tester.widget(find.byType(AppNavigationRail));
      List<String> labels() => [for (final d in rail().destinations) d.label];
      Future<void> setAi(FakeNgxInstance ngx, {required bool enabled}) async {
        ngx.uiSettings = {'ai_enabled': enabled};
        unawaited(
          ProviderScope.containerOf(
            tester.element(find.byType(AppNavigationRail)),
          ).read(capabilitiesProvider.notifier).recheck().catchError((_) {}),
        );
        await tester.pumpAndSettle();
      }

      final ngx = FakeNgxInstance();
      await _pump(tester, ngx: ngx);
      expect(labels(), ['Overview', 'Documents', 'Share links']);
      await openTab(tester, 'Share links');
      expect(rail().selectedIndex, 2);

      await setAi(ngx, enabled: true);
      expect(labels(), ['Overview', 'Documents', 'Chat', 'Share links']);
      expect(rail().selectedIndex, 3);

      // Switched off while open, Chat stays until it is left.
      await openTab(tester, 'Chat');
      await setAi(ngx, enabled: false);
      expect(find.byType(ArchiveChatScreen), findsOneWidget);
      expect(rail().selectedIndex, 2);
      await openTab(tester, 'Overview');
      expect(labels(), ['Overview', 'Documents', 'Share links']);
    });

    testWidgets('keeps the open Share links tab selected when AI is found', (
      tester,
    ) async {
      final ngx = FakeNgxInstance();
      await _pump(tester, ngx: ngx);
      await openTab(tester, 'Share links');

      ngx.uiSettings = {'ai_enabled': true};
      await recheck(tester);
      expect(find.byType(ShareLinksOverviewScreen), findsOneWidget);
      expect(appShellTab('Chat'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
    });
  });

  testWidgets('the Share links tab leads with the menu button, and Metadata '
      'is in the navigation menu, but not the Calendar', (tester) async {
    await _pump(tester);

    await openTab(tester, 'Share links');
    expect(find.byType(ShareLinksOverviewScreen), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    final menu = find.byType(AppModalNavigationRail);
    for (final entry in ['Metadata', 'Settings']) {
      expect(
        find.descendant(of: menu, matching: find.text(entry)),
        findsOneWidget,
      );
    }
    for (final entry in ['Share links', 'Calendar']) {
      expect(
        find.descendant(of: menu, matching: find.text(entry)),
        findsNothing,
      );
    }

    await tester.tap(
      find.descendant(of: menu, matching: find.text('Metadata')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MetadataScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('Paperless-AI shows the same four tabs, the Calendar in the '
      'navigation menu', (tester) async {
    await _pump(tester, active: 'ai');

    for (final tab in ['Overview', 'Documents', 'Chat', 'Share links']) {
      expect(appShellTab(tab), findsOneWidget);
    }
    expect(appShellTab('Calendar'), findsNothing);
    expect(appShellTab('Metadata'), findsNothing);

    await openFromNavigationMenu(tester, 'Calendar');
    expect(find.byType(CalendarScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('the Overview of Paperless-ngx shows no recent chats', (
    tester,
  ) async {
    await _pump(tester);

    expect(overviewScreen, findsOneWidget);
    expect(find.byType(RecentChats), findsNothing);
    expect(find.text('Recent chats'), findsNothing);
  });

  testWidgets('the wide Overview of Paperless-ngx gives the Documents the '
      'full width', (tester) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    await _pump(tester);

    expect(find.byType(RecentChats), findsNothing);
    expect(find.byType(RecentDocuments), findsOneWidget);
    final documents = tester.getRect(find.byType(RecentDocuments));
    final screen = tester.getRect(overviewScreen);
    expect(documents.width, greaterThan(screen.width / 2));
  });

  testWidgets('the Overview of Paperless-AI keeps the recent chats', (
    tester,
  ) async {
    await _pump(tester, active: 'ai');

    expect(find.byType(RecentChats), findsOneWidget);
  });

  testWidgets('switching to a Paperless-ngx Account on the Chat tab shows '
      'the Overview', (tester) async {
    await _pump(tester, active: 'ai');
    await openTab(tester, 'Chat');
    expect(find.byType(ArchiveChatScreen), findsOneWidget);

    await _container(tester)
        .read(connectionControllerProvider.notifier)
        .switchAccount('ngx');
    await tester.pumpAndSettle();

    expect(find.byType(ArchiveChatScreen), findsNothing);
    expect(overviewScreen, findsOneWidget);
    expect(appShellTab('Chat'), findsNothing);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 0);
  });

  testWidgets('switching back to Paperless-AI brings the tabs back', (
    tester,
  ) async {
    await _pump(tester);

    await _container(tester)
        .read(connectionControllerProvider.notifier)
        .switchAccount('ai');
    await tester.pumpAndSettle();

    expect(appShellTab('Chat'), findsOneWidget);
    expect(appShellTab('Share links'), findsOneWidget);
  });

  testWidgets('the Accounts name the Instance Type of each Account', (
    tester,
  ) async {
    await _pump(tester, active: 'ai');

    await _openAccounts(tester);

    expect(find.text('Paperless-AI · Built-in Archive'), findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);
  });

  testWidgets('the Instance screen of a Paperless-ngx Account names its '
      'type and version, and what it does not offer', (tester) async {
    await _pump(tester);

    await _openAccounts(tester);
    expect(find.text('Paperless-ngx'), findsOneWidget);
    expect(find.text('Paperless-AI'), findsOneWidget);
    await tester.tap(find.text('Casey Jones'));
    await tester.pumpAndSettle();

    expect(find.text('Instance type'), findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('2.20.0'), findsOneWidget);
    expect(find.text('Archive mode'), findsNothing);
    expect(find.text('Not available for Paperless-ngx'), findsOneWidget);
    expect(find.text('Disabled on Instance'), findsNWidgets(2));
  });

  testWidgets('the Instance Type is translated to German', (tester) async {
    await pumpTestApp(
      tester,
      locale: const Locale('de'),
      httpAdapter: HostRoutingAdapter({
        Uri.parse(FakeInstance.baseUrl).host: FakeInstance(),
        Uri.parse(FakeNgxInstance.baseUrl).host: FakeNgxInstance(),
      }),
      store: _store('ai'),
    );

    await tester.tap(find.byTooltip('Konten'));
    await tester.pumpAndSettle();

    expect(find.text('Paperless-AI · Integriertes Archiv'), findsOneWidget);
    expect(find.text('Paperless-ngx'), findsOneWidget);
  });
}
