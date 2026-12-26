import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/pinned_documents/pinned_documents_store.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_search_field.dart';
import 'package:paperless_ai/features/home/presentation/overview_greeting.dart';
import 'package:paperless_ai/features/home/presentation/overview_search.dart';
import 'package:paperless_ai/features/home/presentation/overview_stats.dart';
import 'package:paperless_ai/features/home/presentation/pinned_documents.dart';
import 'package:paperless_ai/features/home/presentation/recent_chats.dart';
import 'package:paperless_ai/features/home/presentation/recent_documents.dart';
import 'package:paperless_ai/features/home/presentation/upcoming_events.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_pinned_documents_store.dart';
import '../../support/test_app.dart';

void _setViewport(WidgetTester tester, Size logicalSize) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = logicalSize;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

FakeInstance _populatedInstance({bool calendarEnabled = true}) {
  final instance = FakeInstance(calendarEnabled: calendarEnabled)
    ..documents = const [
      FakeDocument(1, title: 'Electricity Bill', added: '2026-04-01T08:00:00Z'),
      FakeDocument(2, title: 'Lease Agreement', added: '2026-04-02T08:00:00Z'),
    ]
    ..calendarEvents = const [
      FakeCalendarEvent(
        10,
        title: 'Payment due',
        date: '2026-12-20',
        documentId: 1,
        documentTitle: 'Electricity Bill',
      ),
    ];
  return instance;
}

FakePinnedDocumentsStore _pinnedStoreWith(List<PinnedDocument> docs) {
  final store = FakePinnedDocumentsStore();
  for (final doc in docs) {
    store.entries[doc.documentId] = doc;
  }
  return store;
}

Future<void> _pumpOverview(
  WidgetTester tester, {
  required Size viewport,
  FakeInstance? instance,
  FakePinnedDocumentsStore? pinnedDocuments,
}) async {
  _setViewport(tester, viewport);
  await pumpTestApp(
    tester,
    instance: instance ?? _populatedInstance(),
    store: FakeCredentialStore(fakeInstanceCredentials),
    pinnedDocuments: pinnedDocuments,
  );
}

void main() {
  group('Overview responsive layout', () {
    testWidgets('stacks sections vertically on compact screens (< 840dp)', (
      tester,
    ) async {
      final pinned = _pinnedStoreWith([
        PinnedDocument(
          documentId: 1,
          title: 'Electricity Bill',
          pinnedAt: DateTime.utc(2026, 4, 1),
        ),
      ]);
      await _pumpOverview(
        tester,
        viewport: const Size(600, 1200),
        pinnedDocuments: pinned,
      );

      final greetingRect = tester.getRect(find.byType(OverviewGreeting));
      final statsRect = tester.getRect(find.byType(OverviewStatsStrip));
      final pinnedRect = tester.getRect(find.byType(PinnedDocuments));
      final upcomingRect = tester.getRect(find.byType(UpcomingEvents));
      final recentDocsRect = tester.getRect(find.byType(RecentDocuments));
      final recentChatsRect = tester.getRect(find.byType(RecentChats));

      // The stats stay right under the greeting, above the pinned Documents.
      expect(statsRect.top, greaterThanOrEqualTo(greetingRect.bottom - 1));
      expect(pinnedRect.top, greaterThanOrEqualTo(statsRect.bottom - 1));
      expect(pinnedRect.left, closeTo(recentDocsRect.left, 1));
      expect(upcomingRect.left, closeTo(recentDocsRect.left, 1));
      expect(recentChatsRect.left, closeTo(recentDocsRect.left, 1));
      expect(upcomingRect.top, greaterThanOrEqualTo(pinnedRect.bottom - 1));
      expect(recentDocsRect.top, greaterThanOrEqualTo(upcomingRect.bottom - 1));
      expect(
        recentChatsRect.top,
        greaterThanOrEqualTo(recentDocsRect.bottom - 1),
      );
    });

    testWidgets('the pin is a small circle in the accent colour with a full '
        'touch target, and unpins', (tester) async {
      final pinned = _pinnedStoreWith([
        PinnedDocument(
          documentId: 1,
          title: 'Electricity Bill',
          pinnedAt: DateTime.utc(2026, 4, 1),
        ),
      ]);
      await _pumpOverview(
        tester,
        viewport: const Size(600, 1200),
        pinnedDocuments: pinned,
      );

      final pin = find.descendant(
        of: find.byType(PinnedDocuments),
        matching: find.byType(IconButton),
      );
      final colors = Theme.of(tester.element(pin)).colorScheme;
      final style = tester.widget<IconButton>(pin).style!;
      expect(style.backgroundColor!.resolve({}), colors.primaryContainer);
      expect(style.foregroundColor!.resolve({}), colors.primary);
      expect(tester.getSize(pin), const Size.square(48));
      final circle = find.descendant(of: pin, matching: find.byType(Material));
      expect(tester.getSize(circle.first), const Size.square(24));

      await tester.tap(pin);
      await tester.pumpAndSettle();
      expect(pinned.entries, isEmpty);
    });

    testWidgets(
      'places pinned and recent documents beside upcoming dates and recent '
      'chats on expanded screens (>= 840dp)',
      (tester) async {
        final pinned = _pinnedStoreWith([
          PinnedDocument(
            documentId: 1,
            title: 'Electricity Bill',
            pinnedAt: DateTime.utc(2026, 4, 1),
          ),
        ]);
        await _pumpOverview(
          tester,
          viewport: const Size(AppBreakpoints.expanded + 160, 1000),
          pinnedDocuments: pinned,
        );

        final greetingRect = tester.getRect(find.byType(OverviewGreeting));
        final statsRect = tester.getRect(find.byType(OverviewStatsStrip));
        final pinnedRect = tester.getRect(find.byType(PinnedDocuments));
        final recentDocsRect = tester.getRect(find.byType(RecentDocuments));
        final upcomingRect = tester.getRect(find.byType(UpcomingEvents));
        final recentChatsRect = tester.getRect(find.byType(RecentChats));

        // Greeting and stats span the full content width above both columns.
        expect(statsRect.left, closeTo(greetingRect.left, 1));
        expect(statsRect.right, closeTo(greetingRect.right, 1));
        expect(pinnedRect.top, greaterThanOrEqualTo(statsRect.bottom - 1));
        expect(upcomingRect.top, greaterThanOrEqualTo(statsRect.bottom - 1));

        // Primary (left) column: PinnedDocuments then RecentDocuments.
        expect(pinnedRect.left, closeTo(recentDocsRect.left, 1));
        expect(pinnedRect.right, closeTo(recentDocsRect.right, 1));
        expect(recentDocsRect.top, greaterThanOrEqualTo(pinnedRect.bottom - 1));

        // Secondary (right) column: UpcomingEvents then RecentChats.
        expect(upcomingRect.left, closeTo(recentChatsRect.left, 1));
        expect(upcomingRect.right, closeTo(recentChatsRect.right, 1));
        expect(
          recentChatsRect.top,
          greaterThanOrEqualTo(upcomingRect.bottom - 1),
        );

        // Two columns sit side by side without overlapping horizontally.
        expect(upcomingRect.left, greaterThan(recentDocsRect.right));
        expect(upcomingRect.top, closeTo(pinnedRect.top, 1));
      },
    );

    testWidgets(
      'caps and centres OverviewSearch at readingWidth on expanded screens '
      'while keeping it full-width on compact screens',
      (tester) async {
        // Compact: full-width (minus 4dp horizontal padding on each side for
        // the leading menu and trailing avatar icon buttons).
        await _pumpOverview(tester, viewport: const Size(600, 900));
        final compactAppBarRect = tester.getRect(find.byType(AppBar));
        final compactSearchRect = tester.getRect(
          find.descendant(
            of: find.byType(SliverAppBar),
            matching: find.byType(OverviewSearch),
          ),
        );
        expect(
          compactSearchRect.width,
          closeTo(compactAppBarRect.width - 2 * AppSpacingTokens.xs, 1),
        );

        // Expanded: search field is capped at AppBreakpoints.readingWidth and
        // horizontally centred while the menu button stays pinned at the start.
        await _pumpOverview(tester, viewport: const Size(1200, 900));
        final wideAppBarRect = tester.getRect(find.byType(AppBar));
        final wideSearchFieldRect = tester.getRect(
          find.descendant(
            of: find.byType(SliverAppBar),
            matching: find.byType(AppSearchField),
          ),
        );
        expect(
          wideSearchFieldRect.width,
          closeTo(AppBreakpoints.readingWidth, 1),
        );
        expect(
          wideSearchFieldRect.center.dx,
          closeTo(wideAppBarRect.center.dx, 1),
        );
      },
    );

    testWidgets(
      'hides UpcomingEvents when Calendar is unavailable and keeps RecentChats '
      'beside RecentDocuments on expanded screens',
      (tester) async {
        await _pumpOverview(
          tester,
          viewport: const Size(1000, 900),
          instance: _populatedInstance(calendarEnabled: false),
        );

        expect(find.byType(UpcomingEvents), findsNothing);
        final recentDocsRect = tester.getRect(find.byType(RecentDocuments));
        final recentChatsRect = tester.getRect(find.byType(RecentChats));
        expect(recentChatsRect.left, greaterThan(recentDocsRect.right));
        expect(recentChatsRect.top, closeTo(recentDocsRect.top, 1));
      },
    );

    testWidgets(
      'collapses empty primary column when canRead is false and nothing is '
      'pinned on expanded screens',
      (tester) async {
        final instance = _populatedInstance(calendarEnabled: false);
        instance.keys[FakeInstance.validKey] = const FakeApiKey(
          scopes: {'write'},
        );
        await _pumpOverview(
          tester,
          viewport: const Size(1000, 900),
          instance: instance,
        );

        expect(find.byType(RecentDocuments), findsNothing);
        final greetingRect = tester.getRect(find.byType(OverviewGreeting));
        final recentChatsRect = tester.getRect(find.byType(RecentChats));
        expect(recentChatsRect.left, closeTo(greetingRect.left, 1));
        expect(recentChatsRect.right, closeTo(greetingRect.right, 1));
      },
    );

    testWidgets(
      'shows CapabilitiesStateView error full-width and keeps RecentChats '
      'visible on expanded screens',
      (tester) async {
        final instance = _populatedInstance();
        instance.keys[FakeInstance.validKey] = const FakeApiKey(
          rateLimited: true,
          retryAfterSeconds: 10,
        );
        await _pumpOverview(
          tester,
          viewport: const Size(1000, 900),
          instance: instance,
        );

        final greetingRect = tester.getRect(find.byType(OverviewGreeting));
        final errorRow = find.text('Could not check what this Instance allows');
        expect(errorRow, findsOneWidget);
        final recentChatsRect = tester.getRect(find.byType(RecentChats));
        expect(recentChatsRect.left, closeTo(greetingRect.left, 1));
        expect(recentChatsRect.right, closeTo(greetingRect.right, 1));
      },
    );

    testWidgets(
      'supports pull-to-refresh, unified scrolling and FAB clearance on '
      'expanded screens',
      (tester) async {
        final instance = _populatedInstance();
        await _pumpOverview(
          tester,
          viewport: const Size(1000, 500),
          instance: instance,
        );

        // Pull-to-refresh fetches a newly added Document.
        instance.documents = const [
          FakeDocument(3, title: 'Tax Return', added: '2026-04-05T08:00:00Z'),
          FakeDocument(
            1,
            title: 'Electricity Bill',
            added: '2026-04-01T08:00:00Z',
          ),
          FakeDocument(
            2,
            title: 'Lease Agreement',
            added: '2026-04-02T08:00:00Z',
          ),
        ];
        await tester.fling(
          find.byType(OverviewGreeting),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('Tax Return'), findsOneWidget);

        // Both columns scroll together inside one CustomScrollView.
        final docsBefore = tester.getTopLeft(find.byType(RecentDocuments)).dy;
        final chatsBefore = tester.getTopLeft(find.byType(RecentChats)).dy;
        await tester.drag(overviewList, const Offset(0, -200));
        await tester.pumpAndSettle();
        final docsAfter = tester.getTopLeft(find.byType(RecentDocuments)).dy;
        final chatsAfter = tester.getTopLeft(find.byType(RecentChats)).dy;
        expect(docsBefore - docsAfter, greaterThan(0));
        expect(docsBefore - docsAfter, closeTo(chatsBefore - chatsAfter, 1));

        // Scrolling to the end clears the AddDocumentFab.
        await tester.drag(overviewList, const Offset(0, -1000));
        await tester.pumpAndSettle();
        final fabRect = tester.getRect(addDocumentFab);
        final bottomSection = tester.getRect(find.byType(RecentChats));
        expect(bottomSection.bottom, lessThanOrEqualTo(fabRect.top));
      },
    );
  });
}
