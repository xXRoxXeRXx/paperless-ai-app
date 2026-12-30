import 'dart:async';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_card.dart';
import 'package:paperless_ai/features/calendar/presentation/calendar_screen.dart';
import 'package:paperless_ai/features/home/presentation/overview_greeting.dart';
import 'package:paperless_ai/features/home/presentation/overview_stats.dart';

import '../../support/account_switch.dart';
import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _today = DateTime(2026, 11, 27, 9, 0);

Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  DateTime? now,
}) => pumpTestApp(
  tester,
  locale: locale,
  now: now ?? _today,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

void main() {
  group('archive stats strip', () {
    testWidgets(
      'shows total, rolling 7-day added, and rolling 7-day upcoming '
      'as one large and two small cards below the greeting without extra document/calendar calls',
      (tester) async {
        final instance = FakeInstance(calendarEnabled: true)
          ..documents = const [
            // Today (included in 7d)
            FakeDocument(1, title: 'Today doc', added: '2026-11-27T08:00:00Z'),
            // 6 days ago: 2026-11-21 (included in inclusive 7d window)
            FakeDocument(
              2,
              title: 'Boundary doc',
              added: '2026-11-21T12:00:00Z',
            ),
            // 7 days ago: 2026-11-20 (outside 7d window)
            FakeDocument(3, title: 'Older doc', added: '2026-11-20T23:59:00Z'),
            FakeDocument(
              4,
              title: 'Archive doc',
              added: '2026-10-01T10:00:00Z',
            ),
          ]
          ..calendarEvents = const [
            // Past (excluded)
            FakeCalendarEvent(1, title: 'Yesterday', date: '2026-11-26'),
            // Today (included)
            FakeCalendarEvent(2, title: 'Due today', date: '2026-11-27'),
            // +6 days: 2026-12-03 (included in inclusive 7d window)
            FakeCalendarEvent(3, title: 'Due in 6d', date: '2026-12-03'),
            // +7 days: 2026-12-04 (outside 7d window)
            FakeCalendarEvent(4, title: 'Due in 7d', date: '2026-12-04'),
          ];

        await _startConnected(tester, instance);

        final totalTile = find.byKey(const Key('overview-stat-total'));
        final addedTile = find.byKey(const Key('overview-stat-added'));
        final upcomingTile = find.byKey(const Key('overview-stat-upcoming'));
        expect(totalTile, findsOneWidget);
        expect(addedTile, findsOneWidget);
        expect(upcomingTile, findsOneWidget);

        expect(
          find.descendant(of: totalTile, matching: find.text('4')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: totalTile, matching: find.text('All docs')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: addedTile, matching: find.text('2')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: addedTile, matching: find.text('New (7d)')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: upcomingTile, matching: find.text('2')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: upcomingTile, matching: find.text('Due (7d)')),
          findsOneWidget,
        );

        // The total on the large card, the others stacked beside it.
        final greetingRect = tester.getRect(find.byType(OverviewGreeting));
        final totalRect = tester.getRect(totalTile);
        final addedRect = tester.getRect(addedTile);
        final upcomingRect = tester.getRect(upcomingTile);
        expect(totalRect.top, greaterThan(greetingRect.bottom));
        expect(totalRect.top, closeTo(addedRect.top, 0.5));
        expect(totalRect.bottom, closeTo(upcomingRect.bottom, 0.5));
        expect(addedRect.left, greaterThan(totalRect.right));
        expect(upcomingRect.top, greaterThan(addedRect.bottom));
        expect(totalRect.width, greaterThan(addedRect.width));
        expect(addedRect.width, closeTo(upcomingRect.width, 1));
        final card = tester.widget<AppCard>(
          find.descendant(of: totalTile, matching: find.byType(AppCard)),
        );
        final colors = Theme.of(tester.element(totalTile)).colorScheme;
        expect(card.gradient!.colors, [colors.primary, colors.tertiary]);

        // Reuses recentDocuments (limit=3) and upcomingEvents requests (1 each;
        // excludes the startup scope probe on /api/documents?limit=1).
        final docCalls = instance.requests
            .where(
              (r) =>
                  r.uri.path == '/api/documents' &&
                  r.uri.queryParameters['limit'] != '1',
            )
            .length;
        final calCalls = instance.requests
            .where((r) => r.uri.path == '/api/calendar')
            .length;
        expect(docCalls, 1);
        expect(calCalls, 1);
      },
    );

    testWidgets('shows 0 counts instead of hiding permitted tiles', (
      tester,
    ) async {
      final instance = FakeInstance(calendarEnabled: true)
        ..documents = const []
        ..calendarEvents = const [];

      await _startConnected(tester, instance);

      for (final key in const [
        Key('overview-stat-total'),
        Key('overview-stat-added'),
        Key('overview-stat-upcoming'),
      ]) {
        expect(
          find.descendant(of: find.byKey(key), matching: find.text('0')),
          findsOneWidget,
        );
      }
    });

    testWidgets('hides Due tile when calendar is disabled and hides entire '
        'strip without read permission', (tester) async {
      final noCalendar = FakeInstance(calendarEnabled: false)
        ..documents = const [FakeDocument(1, added: '2026-11-27T08:00:00Z')];
      await _startConnected(tester, noCalendar);

      expect(find.byKey(const Key('overview-stat-total')), findsOneWidget);
      expect(find.byKey(const Key('overview-stat-added')), findsOneWidget);
      expect(find.byKey(const Key('overview-stat-upcoming')), findsNothing);

      final noRead = FakeInstance(calendarEnabled: true);
      noRead.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
      await _startConnected(tester, noRead);

      expect(find.byType(OverviewStatsStrip), findsOneWidget);
      expect(find.byKey(const Key('overview-stat-total')), findsNothing);
      expect(find.byKey(const Key('overview-stat-added')), findsNothing);
      expect(find.byKey(const Key('overview-stat-upcoming')), findsNothing);
    });

    testWidgets('tapping Added filters Documents by addedFrom, tapping Total '
        'clears filters, and tapping Due opens Calendar', (tester) async {
      final instance = FakeInstance(calendarEnabled: true)
        ..documents = const [
          FakeDocument(
            1,
            title: 'Recent invoice',
            added: '2026-11-26T10:00:00Z',
          ),
          FakeDocument(2, title: 'Old contract', added: '2026-09-01T10:00:00Z'),
        ]
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'Tax deadline', date: '2026-11-29'),
        ];

      await _startConnected(tester, instance);

      // Tap New (7d) -> Documents tab filtered to addedFrom=2026-11-21.
      await tester.tap(find.byKey(const Key('overview-stat-added')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expect(find.text('Recent invoice'), findsOneWidget);
      expect(find.text('Old contract'), findsNothing);
      final filteredDocCall = instance.requests.lastWhere(
        (r) => r.uri.path == '/api/documents',
      );
      expect(filteredDocCall.uri.queryParameters['addedFrom'], '2026-11-21');

      // Return to Overview and tap Total -> clears the addedFrom filter.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('overview-stat-total')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expect(find.text('Recent invoice'), findsOneWidget);
      expect(find.text('Old contract'), findsOneWidget);
      final unfilteredDocCall = instance.requests.lastWhere(
        (r) => r.uri.path == '/api/documents',
      );
      expect(unfilteredDocCall.uri.queryParameters['addedFrom'], isNull);

      // Return to Overview and tap Due (7d) -> opens the Calendar.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('overview-stat-upcoming')));
      await tester.pumpAndSettle();

      expect(find.byType(CalendarScreen), findsOneWidget);
    });

    testWidgets('pull to refresh updates the stats strip counts', (
      tester,
    ) async {
      final instance = FakeInstance(calendarEnabled: true)
        ..documents = const [
          FakeDocument(1, title: 'First', added: '2026-11-27T08:00:00Z'),
        ]
        ..calendarEvents = const [];

      await _startConnected(tester, instance);

      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-upcoming')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      // Add a new document and an upcoming deadline on the Instance.
      instance
        ..documents = const [
          FakeDocument(1, title: 'First', added: '2026-11-27T08:00:00Z'),
          FakeDocument(2, title: 'Second', added: '2026-11-27T08:30:00Z'),
        ]
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'New deadline', date: '2026-11-28'),
        ];

      await tester.fling(overviewList, const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-added')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-upcoming')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });

    for (final withCount in [true, false]) {
      testWidgets('pull to refresh keeps the counts until the new ones arrive '
          '(${withCount ? 'with' : 'without'} count in the page)', (
        tester,
      ) async {
        final instance = FakeInstance(calendarEnabled: true)
          ..pagesHaveCount = withCount
          ..documents = const [
            FakeDocument(1, title: 'First', added: '2026-11-27T08:00:00Z'),
          ]
          ..calendarEvents = const [
            FakeCalendarEvent(1, title: 'Soon', date: '2026-11-28'),
          ];
        await _startConnected(tester, instance);

        void expectCounts(String count) {
          for (final key in const [
            Key('overview-stat-total'),
            Key('overview-stat-added'),
            Key('overview-stat-upcoming'),
          ]) {
            expect(
              find.descendant(of: find.byKey(key), matching: find.text(count)),
              findsOneWidget,
              reason: '$key',
            );
          }
        }

        expectCounts('1');

        instance
          ..documents = const [
            FakeDocument(1, title: 'First', added: '2026-11-27T08:00:00Z'),
            FakeDocument(2, title: 'Second', added: '2026-11-27T08:30:00Z'),
          ]
          ..calendarEvents = const [
            FakeCalendarEvent(1, title: 'Soon', date: '2026-11-28'),
            FakeCalendarEvent(2, title: 'Later', date: '2026-11-29'),
          ];
        final answers = Completer<void>();
        instance.holdRequest = (_) => answers.future;
        final before = instance.requests.length;
        await tester.fling(overviewList, const Offset(0, 300), 1000);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(instance.requests.length, greaterThan(before));
        expectCounts('1');

        answers.complete();
        await tester.pumpAndSettle();
        expectCounts('2');
      });
    }

    test('an Account switch does not keep the counts of the other '
        'Account', () async {
      final instance = FakeInstance(calendarEnabled: true)
        ..documents = const [FakeDocument(1, added: '2026-11-27T08:00:00Z')];
      final t = await AccountSwitchTest.start(instance);
      final counts = [
        overviewTotalDocumentsProvider,
        overviewUpcomingDeadlinesCountProvider,
      ];
      counts.forEach(t.show);
      await t.settle();
      for (final count in counts) {
        expect(t.container.read(count), isA<AsyncData<StatCount>>());
      }

      final answers = Completer<void>();
      instance.holdRequest = (r) =>
          r.uri.path == '/api/calendar' || r.uri.queryParameters['limit'] == '3'
          ? answers.future
          : null;
      await t.switchTo('b2');
      for (final count in counts) {
        expect(t.container.read(count).value, isNull);
      }

      answers.complete();
      await t.settle();
      for (final count in counts) {
        expect(t.container.read(count), isA<AsyncData<StatCount>>());
      }
    });

    testWidgets('facets error shows em-dash on New (7d) without breaking other '
        'tiles and keeps it tappable', (tester) async {
      final instance = FakeInstance(calendarEnabled: true)
        ..documents = const [
          FakeDocument(1, title: 'Only doc', added: '2026-11-27T08:00:00Z'),
        ]
        ..calendarEvents = const [
          FakeCalendarEvent(1, title: 'Soon', date: '2026-11-28'),
        ]
        ..failRequest = (request) =>
            request.uri.path == '/api/documents/facets' ? 500 : null;

      await _startConnected(tester, instance);

      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-added')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-upcoming')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Still tappable as a navigation shortcut.
      await tester.tap(find.byKey(const Key('overview-stat-added')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
    });

    testWidgets('German labels fit a narrow phone at a large text size', (
      tester,
    ) async {
      // The real font: the test font is far wider.
      final roboto = FontLoader('Roboto');
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        roboto.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
      }
      await roboto.load();
      tester.view
        ..physicalSize = const Size(320, 800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _startConnected(
        tester,
        FakeInstance(calendarEnabled: true),
        locale: const Locale('de'),
      );

      // An overflowing card would report an exception.
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('overview-stat-total')), findsOneWidget);
    });

    testWidgets('German: stat labels are translated', (tester) async {
      final instance = FakeInstance(calendarEnabled: true);
      await _startConnected(tester, instance, locale: const Locale('de'));

      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-total')),
          matching: find.text('Dokumente gesamt'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-added')),
          matching: find.text('Neu (7 Tage)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('overview-stat-upcoming')),
          matching: find.text('Termine nächste Woche'),
        ),
        findsOneWidget,
      );
    });
  });
}
