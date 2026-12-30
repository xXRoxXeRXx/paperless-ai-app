import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_navigation_rail.dart';
import 'package:paperless_ai/core/widgets/app_snack_bar.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_overview_screen.dart';
import 'package:paperless_ai/features/shell/presentation/app_shell.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/app_shell.dart';
import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_preference_store.dart';
import '../../support/predictive_back.dart';
import '../../support/test_app.dart';

Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  FakeChatHistoryStore? history,
  FakePreferenceStore? preferences,
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  history: history,
  preferences: preferences,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

/// The index of the tab the navigation bar shows as selected.
int _selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

/// Asks [question] in the open chat and lets [answer] arrive in full.
Future<void> _ask(
  WidgetTester tester,
  FakeInstance instance,
  String question,
  String answer,
) async {
  instance.chatChunks = [FakeSse.delta(answer), FakeSse.done()];
  instance.documentChatChunks = [FakeSse.delta(answer), FakeSse.done()];
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

/// Whether swiping in from the leading edge opens the navigation menu.
bool _menuSwipeOpens(WidgetTester tester) => tester
    .widget<Scaffold>(
      find.ancestor(of: appShellTabs, matching: find.byType(Scaffold)),
    )
    .drawerEnableOpenDragGesture;

void main() {
  testWidgets('a Document open in the Documents tab keeps the edge swipe '
      'for itself; other tabs open the menu with it', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    await _startConnected(
      tester,
      FakeInstance()..documents = const [FakeDocument(4, title: 'Lease')],
    );
    expect(_menuSwipeOpens(tester), isTrue);

    await openTab(tester, 'Documents');
    expect(_menuSwipeOpens(tester), isTrue);
    await tester.tap(find.text('Lease'));
    await tester.pumpAndSettle();
    expect(_menuSwipeOpens(tester), isFalse);

    for (final tab in ['Overview', 'Chat', 'Share links']) {
      await openTab(tester, tab);
      expect(_menuSwipeOpens(tester), isTrue, reason: tab);
    }
  });

  testWidgets('connected users land on Overview with four tabs', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance());

    for (final label in ['Overview', 'Documents', 'Chat', 'Share links']) {
      expect(appShellTab(label), findsOneWidget);
    }
    expect(appShellTab('Calendar'), findsNothing);
    expect(_selectedTab(tester), 0);
    expect(overviewScreen, findsOneWidget);
  });

  testWidgets('the tabs are labelled in German', (tester) async {
    await _startConnected(tester, FakeInstance(), locale: const Locale('de'));

    for (final label in ['Übersicht', 'Dokumente', 'Chat', 'Freigabelinks']) {
      expect(appShellTab(label), findsOneWidget);
    }
  });

  testWidgets('each tab shows its area', (tester) async {
    final instance = FakeInstance(calendarEnabled: true)
      ..documents = const [FakeDocument(4, title: 'Lease')];
    await _startConnected(tester, instance);

    await openTab(tester, 'Documents');
    expect(find.text('Lease'), findsOneWidget);
    expect(_selectedTab(tester), 1);

    await openTab(tester, 'Chat');
    expect(find.text('Ask your archive'), findsOneWidget);
    expect(_selectedTab(tester), 2);

    await openTab(tester, 'Share links');
    expect(find.byType(ShareLinksOverviewScreen), findsOneWidget);
    expect(_selectedTab(tester), 3);
  });

  testWidgets('the navigation menu offers the Calendar also when Capability '
      'detection failed, which then says so', (tester) async {
    final instance = FakeInstance(calendarEnabled: true)
      ..failRequest = (r) => r.uri.path == '/api/libraries' ? 500 : null;
    await _startConnected(tester, instance);

    await openFromNavigationMenu(tester, 'Calendar');
    expect(
      find.text('Could not check what this Instance allows'),
      findsOneWidget,
    );
  });

  testWidgets('the navigation menu opens the Calendar above the tabs', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance(calendarEnabled: true));

    await openFromNavigationMenu(tester, 'Calendar');
    expect(find.text('No upcoming dates'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(overviewScreen, findsOneWidget);
  });

  testWidgets('switching tabs keeps each tab where it was', (tester) async {
    final instance = FakeInstance()
      ..documents = [
        for (var i = 1; i <= 30; i++) FakeDocument(i, title: 'Document $i'),
      ];
    await _startConnected(tester, instance);
    await openTab(tester, 'Documents');
    await tester.drag(find.text('Document 3'), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.text('Document 1'), findsNothing);
    final shown = find.textContaining(RegExp(r'^Document \d+$'));
    final firstShown = tester.widget<Text>(shown.first).data;
    await openTab(tester, 'Chat');
    await _ask(tester, instance, 'Water costs?', '40 EUR.');

    await openTab(tester, 'Overview');
    await openTab(tester, 'Documents');
    expect(tester.widget<Text>(shown.first).data, firstShown);
    expect(find.text('Document 1'), findsNothing);

    await openTab(tester, 'Chat');
    expect(find.text('Water costs?'), findsOneWidget);
  });

  testWidgets('a past Archive Chat opens in the Chat tab', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await _startConnected(tester, instance, history: history);
    await openTab(tester, 'Chat');
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await tester.tap(find.byTooltip('New chat'));
    await tester.pumpAndSettle();
    await openTab(tester, 'Overview');

    await openPastChatsFromOverview(tester);
    await tester.tap(find.text('Water costs?'));
    await tester.pumpAndSettle();

    expect(_selectedTab(tester), 2);
    expect(find.text('40 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('a past Document Chat opens on top of its Document, and back '
      'leads to the Documents tab', (tester) async {
    final instance = FakeInstance()
      ..documents = const [
        FakeDocument(4, title: 'Lease', mimeType: 'image/png'),
      ];
    final history = FakeChatHistoryStore();
    await _startConnected(tester, instance, history: history);
    await openTab(tester, 'Documents');
    await tester.tap(find.text('Lease'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ask about this document'));
    await tester.pumpAndSettle();
    await _ask(tester, instance, 'Until when?', 'Until 2027.');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openTab(tester, 'Chat');

    await tester.tap(find.byTooltip('Past chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Until when?'));
    await tester.pumpAndSettle();
    expect(find.text('Document Chat'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Lease'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(_selectedTab(tester), 1);
  });

  group('system back', () {
    /// Presses system back; true when it reached the platform, which
    /// closes the app on Android.
    Future<bool> pressBack(WidgetTester tester) async {
      var exited = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') exited = true;
          return null;
        },
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      return exited;
    }

    testWidgets('on a tab other than the Overview leads to the Overview', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance(calendarEnabled: true));

      for (final tab in ['Documents', 'Chat', 'Share links']) {
        await openTab(tester, tab);
        expect(await pressBack(tester), isFalse, reason: tab);
        expect(_selectedTab(tester), 0, reason: tab);
        expect(overviewScreen, findsOneWidget, reason: tab);
      }
    });

    testWidgets('on the Overview leaves the app', (tester) async {
      await _startConnected(tester, FakeInstance());

      expect(await pressBack(tester), isTrue);
    });

    testWidgets('in the Documents tab closes the open Document first, and '
        'the list stays where it was', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 860);
      addTearDown(tester.view.reset);
      await _startConnected(
        tester,
        FakeInstance()
          ..documents = const [
            FakeDocument(4, title: 'Lease', mimeType: 'image/png'),
          ],
      );
      await openTab(tester, 'Documents');
      await tester.tap(find.text('Lease'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);

      expect(await pressBack(tester), isFalse);
      expect(_selectedTab(tester), 1);
      expect(find.text('Lease'), findsOneWidget);

      expect(await pressBack(tester), isFalse);
      expect(_selectedTab(tester), 0);

      await openTab(tester, 'Documents');
      expect(find.text('Lease'), findsOneWidget);
    });

    testWidgets('closes the open navigation menu before leaving the tab', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());
      await openTab(tester, 'Documents');
      await tester.tap(find.byIcon(Icons.menu, skipOffstage: true));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close navigation menu'), findsOneWidget);

      expect(await pressBack(tester), isFalse);
      expect(find.byTooltip('Close navigation menu'), findsNothing);
      expect(_selectedTab(tester), 1);
    });

    testWidgets('on a page over the tabs closes that page', (tester) async {
      await _startConnected(tester, FakeInstance());
      await openTab(tester, 'Documents');
      await tester.tap(find.byIcon(Icons.menu, skipOffstage: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);

      expect(await pressBack(tester), isFalse);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(_selectedTab(tester), 1);
    });
  });

  group('predictive back', () {
    const phone = Size(400, 860);
    final lease = FakeInstance()
      ..documents = const [
        FakeDocument(4, title: 'Lease', mimeType: 'image/png'),
      ];

    Future<void> openLease(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = phone;
      addTearDown(tester.view.reset);
      await _startConnected(tester, lease);
      await openTab(tester, 'Documents');
      await tester.tap(find.text('Lease'));
      await tester.pumpAndSettle();
    }

    /// The Document list, also while the opened Document covers it.
    final documentList = find.byKey(
      const ValueKey('document-list'),
      skipOffstage: false,
    );

    testWidgets('on the open Document previews the list and closes the '
        'Document, then leads to the Overview, then leaves the app', (
      tester,
    ) async {
      await openLease(tester);
      expect(documentList.hitTestable(), findsNothing);

      final exited = await predictiveBack(
        tester,
        whileHeld: () async =>
            expect(find.byKey(const ValueKey('document-list')), findsOne),
      );

      expect(exited, isFalse);
      expect(_selectedTab(tester), 1);
      expect(documentList.hitTestable(), findsOneWidget);

      expect(await predictiveBack(tester), isFalse);
      expect(_selectedTab(tester), 0);

      expect(await predictiveBack(tester), isTrue);
    });

    testWidgets('a cancelled gesture keeps the open Document', (tester) async {
      await openLease(tester);

      await predictiveBack(tester, commit: false);

      expect(documentList.hitTestable(), findsNothing);
      expect(_selectedTab(tester), 1);
    });

    testWidgets('on another tab leads to the Overview and keeps the '
        'Document open in the Documents tab', (tester) async {
      await openLease(tester);
      await openTab(tester, 'Chat');

      expect(await predictiveBack(tester), isFalse);
      expect(_selectedTab(tester), 0);

      await openTab(tester, 'Documents');
      expect(documentList.hitTestable(), findsNothing);
    });

    testWidgets('on a Document Chat over the open Document closes only the '
        'Document Chat', (tester) async {
      await openLease(tester);
      await tester.tap(find.byTooltip('Ask about this document'));
      await tester.pumpAndSettle();
      expect(find.text('Document Chat'), findsOneWidget);

      expect(await predictiveBack(tester), isFalse);

      expect(find.text('Document Chat'), findsNothing);
      expect(_selectedTab(tester), 1);
      expect(documentList.hitTestable(), findsNothing);
    });

    testWidgets('in multiselect leaves multiselect, not the tab', (
      tester,
    ) async {
      await _startConnected(tester, lease);
      await openTab(tester, 'Documents');
      await tester.longPress(find.text('Lease'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      expect(await predictiveBack(tester), isFalse);

      expect(find.text('1 selected'), findsNothing);
      expect(_selectedTab(tester), 1);
    });
  });

  testWidgets('modal expanded navigation rail opens Settings and closes', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance());

    // Open the modal navigation rail from the Overview menu button.
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close navigation menu'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppModalNavigationRail),
        matching: find.byType(AppWordmark),
      ),
      findsOneWidget,
    );
    expect(find.text('Settings'), findsOneWidget);

    // Close it via its header collapse button.
    await tester.tap(find.byTooltip('Close navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close navigation menu'), findsNothing);

    // Open again and navigate to Settings.
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('modal navigation rail shows Trash in Built-in Archive and '
      'opens it', (tester) async {
    final instance = FakeInstance()
      ..trashedDocuments = [
        FakeTrashedDocument(
          const FakeDocument(10, title: 'Deleted Invoice'),
          deletedAt: DateTime.utc(2026, 11, 20).millisecondsSinceEpoch,
          deletedBy: 'anna',
        ),
      ];
    await _startConnected(tester, instance);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Trash'), findsOneWidget);

    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();

    expect(find.text('Deleted Invoice'), findsOneWidget);
  });

  testWidgets('modal navigation rail hides Trash in Companion Mode', (
    tester,
  ) async {
    final instance = FakeInstance(archiveMode: FakeArchiveMode.paperless);
    await _startConnected(tester, instance);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.text('Metadata'), findsOneWidget);
    expect(find.text('Trash'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets(
    'modal navigation rail places Metadata above Trash and opens it',
    (tester) async {
      final instance = FakeInstance()
        ..tags = const [FakeMetadataItem(5, 'Invoice', libraryId: 1)];
      await _startConnected(tester, instance);

      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();

      final metadataY = tester.getTopLeft(find.text('Metadata')).dy;
      final trashY = tester.getTopLeft(find.text('Trash')).dy;
      final settingsY = tester.getTopLeft(find.text('Settings')).dy;
      expect(metadataY, lessThan(trashY));
      expect(trashY, lessThan(settingsY));

      await tester.tap(find.text('Metadata'));
      await tester.pumpAndSettle();

      expect(find.text('Invoice'), findsOneWidget);
    },
  );

  testWidgets('modal navigation rail hides Metadata without read scope', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
    await _startConnected(tester, instance);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.text('Uploads'), findsNothing);
    expect(find.text('Metadata'), findsNothing);
    expect(find.text('Trash'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('modal navigation rail places Uploads at the top with badge and '
      'shows status dot on menu button when uploads are failed', (
    tester,
  ) async {
    final preferences = FakePreferenceStore();
    await UploadQueueStore(preferences).write(const [
      PersistedUploadItem(
        id: 'fail-1',
        fileName: 'Broken.pdf',
        kind: PersistedUploadKind.failed,
        createdAtMs: 1000,
      ),
      PersistedUploadItem(
        id: 'done-1',
        fileName: 'Done.pdf',
        kind: PersistedUploadKind.processed,
        createdAtMs: 2000,
        documentId: 1,
      ),
    ]);
    await _startConnected(tester, FakeInstance(), preferences: preferences);

    // Menu button shows status dot while a failed upload exists.
    expect(find.byKey(const Key('appShellMenuStatusDot')), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    final uploadsY = tester.getTopLeft(find.text('Uploads')).dy;
    final metadataY = tester.getTopLeft(find.text('Metadata')).dy;
    expect(uploadsY, lessThan(metadataY));
    // Only the failed upload counts in the badge (not the completed one).
    expect(
      find.descendant(
        of: find.byType(AppModalNavigationRail),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Uploads'));
    await tester.pumpAndSettle();
    expect(find.text('Broken.pdf'), findsOneWidget);
  });

  for (final viewport in [const Size(400, 800), const Size(1000, 900)]) {
    testWidgets(
      'navigation menu icon stays in the same position across all four tabs '
      '(${viewport.width.toInt()}x${viewport.height.toInt()})',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = viewport;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final instance = FakeInstance(calendarEnabled: true)
          ..documents = const [FakeDocument(1, title: 'Invoice')];
        await _startConnected(tester, instance);

        Offset visibleMenuCenter() =>
            tester.getCenter(find.byIcon(Icons.menu, skipOffstage: true));

        final overviewCenter = visibleMenuCenter();

        await openTab(tester, 'Documents');
        final documentsCenter = visibleMenuCenter();

        await openTab(tester, 'Chat');
        final chatCenter = visibleMenuCenter();

        await openTab(tester, 'Share links');
        final shareLinksCenter = visibleMenuCenter();

        expect(documentsCenter.dx, closeTo(overviewCenter.dx, 0.5));
        expect(documentsCenter.dy, closeTo(overviewCenter.dy, 0.5));
        expect(chatCenter.dx, closeTo(overviewCenter.dx, 0.5));
        expect(chatCenter.dy, closeTo(overviewCenter.dy, 0.5));
        expect(shareLinksCenter.dx, closeTo(overviewCenter.dx, 0.5));
        expect(shareLinksCenter.dy, closeTo(overviewCenter.dy, 0.5));
      },
    );
  }

  group('from 840dp on', () {
    const phone = Size(839, 900);
    const wide = Size(840, 900);

    Future<void> resize(WidgetTester tester, Size size) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
    }

    int railTab(WidgetTester tester) => tester
        .widget<AppNavigationRail>(find.byType(AppNavigationRail))
        .selectedIndex;

    testWidgets('the tabs are in a navigation rail instead of the bar, with '
        'the only menu button', (tester) async {
      await resize(tester, phone);
      await _startConnected(tester, FakeInstance());
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(AppNavigationRail), findsNothing);

      await resize(tester, wide);
      expect(find.byType(NavigationBar), findsNothing);
      for (final (index, tab) in [
        'Overview',
        'Documents',
        'Chat',
        'Share links',
      ].indexed) {
        await openTab(tester, tab);
        expect(railTab(tester), index);
        expect(find.byTooltip('Open navigation menu'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppNavigationRail),
            matching: find.byTooltip('Open navigation menu'),
          ),
          findsOneWidget,
          reason: tab,
        );
      }

      await openFromNavigationMenu(tester, 'Metadata');
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets('resizing keeps the tab, its scroll position and what the '
        'other tabs show', (tester) async {
      await resize(tester, phone);
      final instance = FakeInstance()
        ..documents = [
          for (var i = 1; i <= 30; i++) FakeDocument(i, title: 'Document $i'),
        ];
      await _startConnected(tester, instance);
      await openTab(tester, 'Chat');
      await _ask(tester, instance, 'Water costs?', '40 EUR.');
      await openTab(tester, 'Documents');
      await tester.drag(find.text('Document 3'), const Offset(0, -700));
      await tester.pumpAndSettle();
      double offset() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.descendant(
                    of: find.byKey(const ValueKey('document-list')),
                    matching: find.byType(CustomScrollView),
                  ),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels;
      final before = offset();
      expect(before, greaterThan(0));

      await resize(tester, wide);
      expect(railTab(tester), 1);
      expect(offset(), before);

      await resize(tester, phone);
      expect(_selectedTab(tester), 1);
      expect(offset(), before);

      await resize(tester, wide);
      await openTab(tester, 'Chat');
      expect(find.text('Water costs?'), findsOneWidget);
    });

    testWidgets('the menu button in the rail shows the upload status', (
      tester,
    ) async {
      await resize(tester, wide);
      final preferences = FakePreferenceStore();
      await UploadQueueStore(preferences).write(const [
        PersistedUploadItem(
          id: 'fail-1',
          fileName: 'Broken.pdf',
          kind: PersistedUploadKind.failed,
          createdAtMs: 1000,
        ),
      ]);
      await _startConnected(tester, FakeInstance(), preferences: preferences);

      for (final tab in ['Overview', 'Documents', 'Chat', 'Share links']) {
        await openTab(tester, tab);
        expect(
          find.descendant(
            of: find.byType(AppNavigationRail),
            matching: find.byKey(const Key('appShellMenuStatusDot')),
          ),
          findsOneWidget,
          reason: tab,
        );
      }
    });

    testWidgets('a snack bar leaves the tabs in the rail free', (tester) async {
      const insets = FakeViewPadding(left: 30, bottom: 21);
      tester.view
        ..padding = insets
        ..viewPadding = insets;
      await resize(tester, const Size(844, 390));
      await _startConnected(tester, FakeInstance());
      final messenger = ScaffoldMessenger.of(tester.element(overviewScreen));
      showAppSnackBar(messenger, 'Copied');
      await tester.pumpAndSettle();

      Rect snackBar() => tester.getRect(
        find
            .descendant(
              of: find.byType(SnackBar),
              matching: find.byType(Material),
            )
            .first,
      );
      final rail = tester.getRect(find.byType(AppNavigationRail));
      expect(snackBar().left, rail.right + AppSnackBarTokens.margin);
      expect(snackBar().right, 844 - AppSnackBarTokens.margin);

      // Over the bar of a narrow screen it has the usual margin.
      await resize(tester, const Size(600, 900));
      expect(snackBar().left, 30 + AppSnackBarTokens.margin);
      clearAppSnackBars(messenger);
      await tester.pumpAndSettle();
    });

    testWidgets('a tap on the status bar scrolls the page to its top', (
      tester,
    ) async {
      const bars = FakeViewPadding(top: 24);
      tester.view
        ..padding = bars
        ..viewPadding = bars;
      await resize(tester, const Size(1100, 800));
      await _startConnected(
        tester,
        FakeInstance()
          ..documents = [
            for (var i = 1; i <= 30; i++) FakeDocument(i, title: 'Document $i'),
          ],
      );
      await openTab(tester, 'Documents');
      await tester.drag(find.text('Document 3'), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Document 1'), findsNothing);

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.statusBar.name,
        SystemChannels.statusBar.codec.encodeMethodCall(
          const MethodCall('handleScrollToTop'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Document 1'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('the system bar icons still follow the theme with the bar at '
        'the side of the rail', (tester) async {
      const bars = FakeViewPadding(left: 48, top: 24);
      tester.view
        ..padding = bars
        ..viewPadding = bars;
      await resize(tester, const Size(900, 400));
      await _startConnected(tester, FakeInstance());

      expect(
        SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
        Brightness.dark,
      );
    });
  });

  testWidgets('menu button semantics announce upload status only while the '
      'dot shows', (tester) async {
    Future<void> pumpMenu({
      required bool showStatusDot,
      bool statusIsError = false,
    }) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AppShellMenu(
            open: () {},
            showStatusDot: showStatusDot,
            statusIsError: statusIsError,
            child: const AppShellMenuButton(),
          ),
        ),
      ),
    );

    final semantics = tester.ensureSemantics();
    try {
      await pumpMenu(showStatusDot: false);
      expect(
        tester.getSemantics(find.byType(AppShellMenuButton)),
        matchesSemantics(
          isButton: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
          tooltip: 'Open navigation menu',
        ),
      );

      await pumpMenu(showStatusDot: true, statusIsError: false);
      expect(
        tester.getSemantics(find.byType(AppShellMenuButton)),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          label: 'Open navigation menu, uploads running',
        ),
      );

      await pumpMenu(showStatusDot: true, statusIsError: true);
      expect(
        tester.getSemantics(find.byType(AppShellMenuButton)),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          label: 'Open navigation menu, upload failed',
        ),
      );
    } finally {
      semantics.dispose();
    }
  });
}
