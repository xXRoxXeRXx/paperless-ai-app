import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
import 'package:paperless_ai/core/widgets/app_button.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/core/widgets/app_segmented_list.dart';
import 'package:paperless_ai/core/widgets/user_avatar.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_event_item.dart';
import 'package:paperless_ai/features/documents/presentation/documents_search_header.dart';

import '../../support/app_shell.dart';

import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Starts the app already connected to [instance], on the Overview.
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  FakeChatHistoryStore? history,
  Locale locale = const Locale('en'),
  DateTime? now,
}) => pumpTestApp(
  tester,
  locale: locale,
  now: now,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
  history: history,
);

void main() {
  group('header', () {
    testWidgets('shows menu left, centred search field in the middle and '
        'avatar on the right, all vertically centred', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(hasAvatar: true);
      await _startConnected(tester, instance);

      final appBar = find.byType(SliverAppBar);
      final search = find.descendant(
        of: appBar,
        matching: find.byType(AppSearchField),
      );
      final menu = find.descendant(
        of: appBar,
        matching: find.byIcon(Icons.menu),
      );
      final avatar = find.descendant(
        of: appBar,
        matching: find.byType(CircleAvatar),
      );
      expect(search, findsOneWidget);
      expect(menu, findsOneWidget);
      expect(avatar, findsOneWidget);
      expect(
        find.descendant(of: search, matching: find.byIcon(Icons.menu)),
        findsNothing,
      );
      expect(
        find.descendant(of: search, matching: find.byIcon(Icons.search)),
        findsNothing,
      );
      expect(
        find.descendant(of: search, matching: find.byType(CircleAvatar)),
        findsNothing,
      );
      final appBarRect = tester.getRect(find.byType(AppBar));
      final menuRect = tester.getRect(menu);
      final searchRect = tester.getRect(search);
      final avatarRect = tester.getRect(avatar);
      expect(menuRect.center.dy, closeTo(searchRect.center.dy, 1));
      expect(avatarRect.center.dy, closeTo(searchRect.center.dy, 1));
      expect(menuRect.right, lessThanOrEqualTo(searchRect.left));
      expect(avatarRect.left, greaterThanOrEqualTo(searchRect.right));
      expect(
        searchRect.left - appBarRect.left,
        closeTo(appBarRect.right - searchRect.right, 1),
      );
      expect(avatarRect.width, avatarRect.height);
    });

    testWidgets('without a profile picture shows the initials of the '
        'display name in a coloured circle instead', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        displayName: 'Anna Schmidt',
      );
      await _startConnected(tester, instance);

      final avatar = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(CircleAvatar),
      );
      expect(avatar, findsOneWidget);
      expect(
        find.descendant(of: avatar, matching: find.text('AS')),
        findsOneWidget,
      );
      final circle = tester.widget<CircleAvatar>(avatar);
      final colors = Theme.of(tester.element(avatar)).colorScheme;
      expect(circle.backgroundColor, colors.primaryContainer);
      expect(circle.foregroundColor, colors.onPrimaryContainer);
      expect(
        _shownStyle(tester, find.text('AS')).color,
        colors.onPrimaryContainer,
      );
    });

    testWidgets('a ring in the accent colour surrounds the avatar', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      final ring = find.descendant(
        of: find.byType(UserAvatarCircle),
        matching: find.byType(Container),
      );
      final decoration =
          tester.widget<Container>(ring.first).decoration! as BoxDecoration;
      final colors = Theme.of(tester.element(ring.first)).colorScheme;
      expect((decoration.border! as Border).top.color, colors.primary);
      expect(tester.getSize(ring.first), const Size.square(32));
    });

    testWidgets('highlights only the next date, and See all is bold with a '
        'chevron', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final instance = FakeInstance(calendarEnabled: true)
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'Bill', date: '2026-11-29'),
          FakeCalendarEvent(2, title: 'Notice', date: '2026-12-08'),
        ];
      await _startConnected(tester, instance, now: DateTime(2026, 11, 27, 9));

      expect(
        tester
            .widgetList<CalendarDayBadge>(find.byType(CalendarDayBadge))
            .map((badge) => badge.highlighted),
        [true, false],
      );
      final colors = Theme.of(
        tester.element(find.byType(CalendarDayBadge).first),
      ).colorScheme;
      expect(_shownStyle(tester, find.text('in 2 days')).color, colors.primary);
      expect(
        _shownStyle(tester, find.text('in 11 days')).color,
        colors.onSurfaceVariant,
      );

      final seeAll = find.widgetWithText(AppButton, 'See all').first;
      final label = find.descendant(of: seeAll, matching: find.text('See all'));
      final chevron = find.descendant(
        of: seeAll,
        matching: find.byIcon(Icons.chevron_right),
      );
      expect(_shownStyle(tester, label).fontWeight, FontWeight.w700);
      expect(
        tester.getRect(chevron).left,
        greaterThan(tester.getRect(label).right),
      );
    });

    testWidgets('without a display name takes the initial of the username', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      final avatar = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(CircleAvatar),
      );
      expect(
        find.descendant(of: avatar, matching: find.text('A')),
        findsOneWidget,
      );
    });

    testWidgets('tapping the avatar opens the Accounts', (tester) async {
      await _startConnected(tester, FakeInstance());

      await tester.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(CircleAvatar),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Accounts'), findsOneWidget);
      expect(find.text('Add account'), findsOneWidget);
    });

    testWidgets('a key without a user shows a person icon so the Accounts '
        'stay reachable', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
      await _startConnected(tester, instance);

      final avatar = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(CircleAvatar),
      );
      expect(avatar, findsOneWidget);
      expect(
        find.descendant(
          of: avatar,
          matching: find.byIcon(Icons.person_outline),
        ),
        findsOneWidget,
      );

      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Accounts'), findsOneWidget);
    });

    testWidgets('the app bar shows a search field with the avatar outside it '
        'and no logo, "Paperless-AI" text or version', (tester) async {
      await _startConnected(tester, FakeInstance(version: '4.6.1'));

      final appBar = find.byType(SliverAppBar);
      final searchBar = find.descendant(
        of: appBar,
        matching: find.byType(AppSearchField),
      );
      expect(searchBar, findsOneWidget);
      expect(
        find.descendant(of: appBar, matching: find.byType(CircleAvatar)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: searchBar, matching: find.byType(CircleAvatar)),
        findsNothing,
      );
      expect(
        find.descendant(of: appBar, matching: find.byType(AppBrandMark)),
        findsNothing,
      );
      expect(
        find.descendant(of: appBar, matching: find.text('Paperless-AI')),
        findsNothing,
      );
      expect(find.text('v4.6.1'), findsNothing);
    });

    testWidgets('titled screens render their app bar titles in titleLarge', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      await tester.tap(find.byTooltip('Accounts'));
      await tester.pumpAndSettle();
      final accountsTitle = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Accounts'),
      );
      final titleStyle = _shownStyle(tester, accountsTitle);
      final expected = Theme.of(tester.element(accountsTitle))
          .textTheme
          .titleLarge!;

      expect(titleStyle.fontSize, expected.fontSize);
      expect(titleStyle.fontWeight, expected.fontWeight);
    });

    testWidgets('the floating app bar scrolls away on scroll down and returns '
        'when scrolling up', (tester) async {
      final instance = FakeInstance()
        ..documents = [
          for (var i = 1; i <= 3; i++)
            FakeDocument(
              i,
              title: 'Document $i',
              added: '2026-11-20T08:00:00Z',
            ),
        ];
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'First question', day: 1);
      _saveChat(history, 'archive-2', 'Second question', day: 2);
      _saveChat(history, 'archive-3', 'Third question', day: 3);
      await _startConnected(tester, instance, history: history);

      final searchBar = find.byType(AppSearchField);
      expect(searchBar, findsOneWidget);
      final initialTop = tester.getTopLeft(searchBar).dy;

      // Scroll down far enough to push the floating app bar off screen.
      await tester.drag(overviewList, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(searchBar, findsNothing);

      // Scrolling back up brings the floating app bar back immediately.
      await tester.timedDrag(
        overviewList,
        const Offset(0, 120),
        const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
      expect(searchBar, findsOneWidget);
      expect(tester.getTopLeft(searchBar).dy, closeTo(initialTop, 1));

      // Floated back in over scrolled content, it keeps the page background.
      final context = tester.element(searchBar);
      final appBarMaterial = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(SliverAppBar),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(appBarMaterial.color, Theme.of(context).scaffoldBackgroundColor);
    });

    testWidgets('paints a semi-transparent status bar scrim at the top when '
        'the view has status bar padding', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetPadding);

      await _startConnected(tester, FakeInstance());

      final scrimFinder = find.byKey(const Key('overview-status-bar-scrim'));
      expect(scrimFinder, findsOneWidget);
      final rect = tester.getRect(scrimFinder);
      expect(rect.top, 0);
      expect(rect.height, closeTo(24 / tester.view.devicePixelRatio, 0.5));
      final color = tester.widget<ColoredBox>(scrimFinder).color;
      expect(color.a, greaterThan(0));
      expect(color.a, lessThan(1));
    });

    testWidgets('leaves out the connection card and the quick actions', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      expect(find.text('You are connected'), findsNothing);
      expect(find.text('https://fake.instance'), findsNothing);
      expect(find.text('Quick actions'), findsNothing);
      expect(find.text('Browse documents'), findsNothing);
      expect(find.text('Archive Chat'), findsNothing);
      expect(find.text('Past chats'), findsNothing);
      expect(find.text('Libraries'), findsNothing);
    });
  });

  group('greeting', () {
    // Friday, 27 November 2026.
    DateTime at(int hour) => DateTime(2026, 11, 27, hour, 30);

    testWidgets('shows a morning greeting with the username, without a date', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance(), now: at(8));

      expect(find.text('Friday, November 27'), findsNothing);
      expect(find.text('Good morning anna'), findsOneWidget);
      expect(
        _shownStyle(tester, find.text('Good morning anna')).fontWeight,
        FontWeight.w700,
      );
    });

    testWidgets('sets the greeting 12dp below the app bar', (tester) async {
      await _startConnected(tester, FakeInstance(), now: at(8));

      final greeting = tester.getRect(find.text('Good morning anna'));
      final bar = tester.getRect(find.byType(AppBar));
      expect(greeting.top - bar.bottom, closeTo(12, 0.5));
    });

    testWidgets('greets in the afternoon and in the evening', (tester) async {
      await _startConnected(tester, FakeInstance(), now: at(14));
      expect(find.text('Good afternoon anna'), findsOneWidget);

      await _startConnected(tester, FakeInstance(), now: at(20));
      expect(find.text('Good evening anna'), findsOneWidget);
    });

    testWidgets('leaves out the comma and name for a key without a '
        'username', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
      await _startConnected(tester, instance, now: at(8));

      expect(find.text('Good morning'), findsOneWidget);
      expect(find.textContaining('Good morning,'), findsNothing);
    });

    testWidgets('greets by the display name when the Instance reports one', (
      tester,
    ) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        displayName: 'Anna Schmidt',
      );
      await _startConnected(tester, instance, now: at(8));

      expect(find.text('Good morning Anna Schmidt'), findsOneWidget);
      expect(find.text('Good morning anna'), findsNothing);
    });

    testWidgets('falls back to the username when the display name is empty', (
      tester,
    ) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        displayName: '  ',
      );
      await _startConnected(tester, instance, now: at(8));

      expect(find.text('Good morning anna'), findsOneWidget);
    });

    testWidgets('German: greetings are translated and no date is shown', (
      tester,
    ) async {
      const de = Locale('de');
      await _startConnected(tester, FakeInstance(), now: at(8), locale: de);
      expect(find.text('Freitag, 27. November'), findsNothing);
      expect(find.text('Guten Morgen anna'), findsOneWidget);

      await _startConnected(tester, FakeInstance(), now: at(14), locale: de);
      expect(find.text('Guten Tag anna'), findsOneWidget);

      final legacy = FakeInstance();
      legacy.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
      await _startConnected(tester, legacy, now: at(20), locale: de);
      expect(find.text('Guten Abend'), findsOneWidget);
    });
  });

  group('search', () {
    testWidgets('sits flat in the app bar, above the greeting, '
        'without filter or semantic toggle', (tester) async {
      final instance = FakeInstance()
        ..semanticSources = const [
          FakeSemanticSource(9, title: 'Electricity bill', score: 0.9),
        ];
      await _startConnected(tester, instance, now: _morning);

      final field = _overviewSearchField();
      expect(field, findsOneWidget);
      expect(
        find.descendant(of: find.byType(SliverAppBar), matching: field),
        findsOneWidget,
      );
      final searchBarFinder = find.byType(AppSearchField);
      final material = tester.widget<Material>(
        find
            .descendant(of: searchBarFinder, matching: find.byType(Material))
            .first,
      );
      final colors = Theme.of(tester.element(searchBarFinder)).colorScheme;
      expect(material.elevation, 0);
      expect(material.color, colors.itemSurface);
      expect(tester.widget<TextField>(field).textAlign, TextAlign.center);
      expect(
        find.descendant(
          of: find.byType(SliverAppBar),
          matching: find.byIcon(Icons.menu),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: searchBarFinder, matching: find.byIcon(Icons.menu)),
        findsNothing,
      );
      expect(
        tester.getTopLeft(field).dy,
        lessThan(tester.getTopLeft(find.text('Good morning anna')).dy),
      );
      expect(find.byTooltip('Search by meaning'), findsNothing);
      expect(find.byTooltip('Filters'), findsNothing);
    });

    testWidgets('submitting a query shows the matching Documents in the '
        'Documents tab and clears the Overview field', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Gas bill'),
          FakeDocument(2, title: 'Water bill'),
        ];
      await _startConnected(tester, instance);

      await tester.enterText(_overviewSearchField(), '  gas ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(_selectedTab(tester), 1);
      expect(find.text('Gas bill'), findsOneWidget);
      expect(find.text('Water bill'), findsNothing);
      expect(
        instance.requests.where(
          (r) =>
              r.uri.path == '/api/documents' &&
              r.uri.queryParameters['q'] == 'gas',
        ),
        isNotEmpty,
      );
      expect(_searchText(tester, find.byType(DocumentsSearchHeader)), 'gas');

      await openTab(tester, 'Overview');
      expect(_searchText(tester, overviewScreen), isEmpty);
    });

    testWidgets('shows the words in the Documents search field also when '
        'the Documents tab was open before', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Gas bill'),
          FakeDocument(2, title: 'Water bill'),
        ];
      await _startConnected(tester, instance);
      await openTab(tester, 'Documents');
      await openTab(tester, 'Overview');

      await tester.enterText(_overviewSearchField(), 'water');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(_selectedTab(tester), 1);
      expect(find.text('Water bill'), findsOneWidget);
      expect(find.text('Gas bill'), findsNothing);
      expect(_searchText(tester, find.byType(DocumentsSearchHeader)), 'water');
    });

    testWidgets('a blank query stays on the Overview and searches nothing', (
      tester,
    ) async {
      final instance = FakeInstance();
      await _startConnected(tester, instance);

      await tester.enterText(_overviewSearchField(), '   ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(_selectedTab(tester), 0);
      expect(find.byType(DocumentsSearchHeader), findsNothing);
    });
  });

  group('recent documents', () {
    testWidgets('shows the three most recently added Documents, and opens '
        'one in Document Detail', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Oldest', added: '2026-09-01T08:00:00Z'),
          FakeDocument(2, title: 'Newest', added: '2026-11-20T08:00:00Z'),
          FakeDocument(3, title: 'Middle', added: '2026-10-01T08:00:00Z'),
          FakeDocument(4, title: 'Newer', added: '2026-11-01T08:00:00Z'),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Recent documents'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();
      final newest = find.text('Newest');
      await tester.scrollUntilVisible(
        find.text('Middle'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();
      expect(newest, findsOneWidget);
      expect(find.text('Newer'), findsOneWidget);
      expect(find.text('Oldest'), findsNothing);

      await tester.ensureVisible(newest);
      await tester.pumpAndSettle();
      await tester.tap(newest);
      await tester.pumpAndSettle();

      expect(find.byTooltip('Details'), findsOneWidget);
      expect(
        instance.requests.where((r) => r.uri.path == '/api/documents/2'),
        isNotEmpty,
      );
    });

    testWidgets('show the same row as the Documents list: thumbnail, '
        'correspondent above the title, the date beside it and the tag '
        'names below', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(
            1,
            title: 'Gas bill',
            created: '2026-10-03',
            added: '2026-11-20T08:00:00Z',
            correspondent: 3,
            tags: [5, 7],
          ),
          FakeDocument(
            2,
            title: 'Rent',
            created: '2026-09-01',
            added: '2026-11-10T08:00:00Z',
            correspondent: null,
            tags: [],
          ),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Rent'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      for (final title in ['Gas bill', 'Rent']) {
        final row = find.ancestor(
          of: find.text(title),
          matching: find.byType(ListTile),
        );
        expect(
          find.descendant(of: row, matching: find.byType(Image)),
          findsOneWidget,
          reason: '$title shows its thumbnail',
        );
      }
      expect(find.text('ACME Corp'), findsOneWidget);
      expect(find.text('Oct 3'), findsOneWidget);
      expect(find.text('Invoice · Tax'), findsOneWidget);
      final correspondentTop = tester.getTopLeft(find.text('ACME Corp')).dy;
      final titleTop = tester.getTopLeft(find.text('Gas bill')).dy;
      final tagsTop = tester.getTopLeft(find.text('Invoice · Tax')).dy;
      expect(correspondentTop, lessThan(titleTop));
      expect(titleTop, lessThan(tagsTop));
    });

    testWidgets('sit each in a card of its own, apart from the next', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Gas bill', added: '2026-11-20T08:00:00Z'),
          FakeDocument(2, title: 'Rent', added: '2026-11-10T08:00:00Z'),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Rent'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      _expectSeparateCards(tester, find.text('Gas bill'), find.text('Rent'));
    });

    testWidgets('keep a long title to one line, ending in an ellipsis', (
      tester,
    ) async {
      const long =
          'Annual statement of the municipal utilities for electricity, '
          'gas and water, including the meter readings of every quarter';
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: long, added: '2026-11-20T08:00:00Z'),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text(long),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      final title = tester.widget<Text>(find.text(long));
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
    });

    testWidgets('pull to refresh brings in a newly added Document', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Old letter')];
      await _startConnected(tester, instance, now: DateTime(2026, 11, 27, 8));
      instance.documents = const [
        FakeDocument(2, title: 'New letter', added: '2026-11-25T08:00:00Z'),
        FakeDocument(1, title: 'Old letter'),
      ];

      await tester.fling(
        find.text('Good morning anna'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('New letter'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('New letter'), findsOneWidget);
    });

    testWidgets('that could not load can be tried again', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Gas bill')]
        // Fails listing Documents, but not the read probe of the
        // Capabilities, which asks for a single one.
        ..failRequest = (request) =>
            request.uri.path == '/api/documents' &&
                request.uri.queryParameters['limit'] != '1'
            ? 500
            : null;
      await _startConnected(tester, instance);

      final failed = find.text('Could not load the latest documents.');
      await tester.scrollUntilVisible(failed, 100, scrollable: overviewList);
      expect(find.text('Gas bill'), findsNothing);

      instance.failRequest = null;
      final tryAgain = find.text('Try again');
      await tester.ensureVisible(tryAgain);
      await tester.pumpAndSettle();
      await tester.tap(tryAgain);
      await tester.pumpAndSettle();

      expect(failed, findsNothing);
      expect(find.text('Gas bill'), findsOneWidget);
    });

    testWidgets('are left out for a key without read permission', (
      tester,
    ) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(
        find.text('Recent chats'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('Recent documents'), findsNothing);
    });
  });

  group('recent chats', () {
    testWidgets('shows the three latest chats, most recent first', (
      tester,
    ) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'First question', day: 1);
      _saveChat(history, 'archive-2', 'Second question', day: 2);
      _saveChat(history, 'document-42', 'Third question', day: 3);
      _saveChat(history, 'archive-4', 'Fourth question', day: 4);
      await _startConnected(tester, FakeInstance(), history: history);

      await tester.scrollUntilVisible(
        find.text('Second question'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();
      expect(find.text('First question'), findsNothing);
      final fourth = tester.getTopLeft(find.text('Fourth question')).dy;
      final third = tester.getTopLeft(find.text('Third question')).dy;
      final second = tester.getTopLeft(find.text('Second question')).dy;
      expect(fourth < third && third < second, isTrue);
    });

    testWidgets('sit each in a card of its own, apart from the next', (
      tester,
    ) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'First question', day: 1);
      _saveChat(history, 'archive-2', 'Second question', day: 2);
      await _startConnected(tester, FakeInstance(), history: history);

      await tester.scrollUntilVisible(
        find.text('First question'),
        100,
        scrollable: overviewList,
      );
      await tester.pumpAndSettle();

      _expectSeparateCards(
        tester,
        find.text('Second question'),
        find.text('First question'),
      );
    });

    testWidgets('tapping a past Archive Chat resumes it in the Chat tab', (
      tester,
    ) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'Water costs?', answer: '40 EUR.');
      await _startConnected(tester, FakeInstance(), history: history);

      await _tapRecent(tester, find.text('Water costs?'));

      expect(_selectedTab(tester), 2);
      expect(find.text('40 EUR.'), findsOneWidget);
    });

    testWidgets('tapping a past Document Chat resumes it', (tester) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'document-42', 'Who sent it?', answer: 'ACME Corp.');
      // An image, so no PDF view keeps timers running below the chat.
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, mimeType: 'image/png')];
      await _startConnected(tester, instance, history: history);

      await _tapRecent(tester, find.text('Who sent it?'));

      expect(find.text('ACME Corp.'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      // Lets the file of the Document below finish loading.
      await tester.pump();
      await tester.pumpAndSettle();
    });

    testWidgets('says where chats will show while there are none', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      await tester.scrollUntilVisible(
        find.text('Your chats will show up here.'),
        100,
        scrollable: overviewList,
      );
      expect(find.text('Your chats will show up here.'), findsOneWidget);
    });
  });

  testWidgets('German: previews are translated', (tester) async {
    await _startConnected(tester, FakeInstance(), locale: const Locale('de'));

    await tester.scrollUntilVisible(
      find.text('Letzte Chats'),
      100,
      scrollable: overviewList,
    );
    expect(find.text('Neueste Dokumente'), findsOneWidget);
    expect(find.text('Deine Chats erscheinen hier.'), findsOneWidget);
  });
}

/// Friday, 27 November 2026, in the morning.
final _morning = DateTime(2026, 11, 27, 8, 30);

/// The search field on the Overview.
Finder _overviewSearchField() =>
    find.descendant(of: overviewScreen, matching: find.byType(TextField));

/// The text in the search field inside [area].
String _searchText(WidgetTester tester, Finder area) => tester
    .widget<TextField>(
      find.descendant(of: area, matching: find.byType(TextField)),
    )
    .controller!
    .text;

int _selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

/// Stores a past chat with [question] (and [answer]) on the device, as if
/// it ended on November [day].
void _saveChat(
  FakeChatHistoryStore history,
  String id,
  String question, {
  String answer = 'An answer.',
  int day = 1,
}) => history.records[id] = jsonEncode({
  'id': id,
  'updatedAt': DateTime.utc(2026, 11, day).toIso8601String(),
  'messages': [
    {'role': 'user', 'text': question},
    {'role': 'assistant', 'text': answer, 'state': 'complete'},
  ],
});

/// Expects the recent items [upper] and [lower] each on a surface of its
/// own, the Material 3 segmented-list hairline (2dp) apart.
void _expectSeparateCards(WidgetTester tester, Finder upper, Finder lower) {
  Finder segment(Finder item) =>
      find.ancestor(of: item, matching: find.byType(AppListSegment));
  expect(segment(upper), findsOneWidget);
  expect(segment(lower), findsOneWidget);
  final upperRect = tester.getRect(segment(upper));
  final lowerRect = tester.getRect(segment(lower));
  expect(lowerRect.top - upperRect.bottom, 2);
}

/// Scrolls the Overview to the recent item [target] and taps it.
Future<void> _tapRecent(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 100, scrollable: overviewList);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The style [text] is painted in, after the app bar's and the theme's
/// defaults are applied.
TextStyle _shownStyle(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(text).text.style!;
