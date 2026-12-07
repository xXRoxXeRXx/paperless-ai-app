import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/app/router.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_overview_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';
import '../../support/test_container.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Map<String, Object?> _link({
  required int id,
  required int documentId,
  int? expiresAt = 1733404800000,
  bool expired = false,
  String fileVersion = 'archive',
  int downloads = 0,
  int? lastAccessAt,
  String createdBy = 'alice',
}) => {
  'id': id,
  'documentId': documentId,
  'url': 'https://fake.instance/share/link$id',
  'createdAt': 1732800000000,
  'createdBy': createdBy,
  'expiresAt': expiresAt,
  'expired': expired,
  'fileVersion': fileVersion,
  'downloads': downloads,
  'lastAccessAt': lastAccessAt,
};

Future<void> _openNavigationMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
}

Future<void> _openOverview(
  WidgetTester tester,
  FakeInstance instance, {
  FakeShareService? share,
  List<Override> overrides = const [],
}) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    share: share,
    store: FakeCredentialStore(_credentials),
    overrides: overrides,
  );
  await _openNavigationMenu(tester);
  await tester.tap(find.text('Share links'));
  await tester.pumpAndSettle();
}

Future<void> _runLinkAction(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Link actions').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  late FakeInstance instance;

  setUp(() {
    instance = FakeInstance()
      ..shareLinks = true
      ..shareLinkList = true
      ..documents = const [
        FakeDocument(1, title: 'Tax Return 2025', libraryId: 1),
        FakeDocument(2, title: 'Rental Contract', libraryId: 1),
      ];
  });

  group('navigation rail entry', () {
    testWidgets('is shown when shareLinksOverview is available', (
      tester,
    ) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
      );

      await _openNavigationMenu(tester);

      expect(find.text('Share links'), findsOneWidget);
    });

    testWidgets('is hidden when shareLinkList is absent (4.8.x)', (
      tester,
    ) async {
      instance.shareLinkList = null;
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
      );

      await _openNavigationMenu(tester);

      expect(find.text('Share links'), findsNothing);
    });

    testWidgets('is hidden when the user has only viewer Libraries', (
      tester,
    ) async {
      instance.libraries = const [
        FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
      ];
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
      );

      await _openNavigationMenu(tester);

      expect(find.text('Share links'), findsNothing);
    });
  });

  group('Capability gate', () {
    Future<void> openRouteDirectly(WidgetTester tester) async {
      await pumpTestApp(
        tester,
        locale: const Locale('en'),
        instance: instance,
        store: FakeCredentialStore(_credentials),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      container.read(routerProvider).go(AppRoutes.shareLinks);
      await tester.pumpAndSettle();
    }

    bool listRequested() => instance.requests.any(
      (r) => r.method == 'GET' && r.uri.path == '/api/share-links',
    );

    testWidgets('shows the unavailable view and makes no share links request '
        'when the Instance has no share link list', (tester) async {
      instance.shareLinkList = null;

      await openRouteDirectly(tester);

      expect(
        find.textContaining('The share links overview needs Paperless-AI 4.9'),
        findsOneWidget,
      );
      expect(find.text('Active'), findsNothing);
      expect(listRequested(), isFalse);
    });

    testWidgets('shows the unavailable view when the user has only viewer '
        'Libraries', (tester) async {
      instance.libraries = const [
        FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
      ];

      await openRouteDirectly(tester);

      expect(
        find.textContaining('The share links overview needs Paperless-AI 4.9'),
        findsOneWidget,
      );
      expect(listRequested(), isFalse);
    });

    testWidgets('loads the links when the route is opened with the '
        'Capability', (tester) async {
      instance.shareLinkRecords = [_link(id: 1, documentId: 1)];

      await openRouteDirectly(tester);

      expect(find.text('Tax Return 2025'), findsOneWidget);
      expect(listRequested(), isTrue);
    });
  });

  testWidgets('lists active links by default and switches to expired links', (
    tester,
  ) async {
    instance.shareLinkRecords = [
      _link(
        id: 1,
        documentId: 1,
        downloads: 2,
        lastAccessAt: 1732790000000,
        fileVersion: 'original',
      ),
      _link(id: 2, documentId: 2, expired: true, createdBy: 'bob'),
    ];

    await _openOverview(tester, instance);

    final titleFinder = find.text('Tax Return 2025');
    expect(titleFinder, findsOneWidget);
    final titleWidget = tester.widget<Text>(titleFinder);
    expect(titleWidget.maxLines, 1);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(
      find.textContaining('https://fake.instance/share/link1'),
      findsNothing,
    );
    final statusFinder = find.text('Valid until Dec 5, 2024 · Original file');
    expect(statusFinder, findsOneWidget);
    final statusWidget = tester.widget<Text>(statusFinder);
    expect(statusWidget.maxLines, 1);
    expect(statusWidget.overflow, TextOverflow.ellipsis);
    expect(find.text('2 downloads · last opened Nov 28, 2024'), findsOneWidget);
    expect(find.text('Created by alice'), findsOneWidget);
    expect(find.text('Rental Contract'), findsNothing);

    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();

    expect(find.text('Rental Contract'), findsOneWidget);
    expect(
      find.textContaining('https://fake.instance/share/link2'),
      findsNothing,
    );
    expect(find.text('Created by bob'), findsOneWidget);
    expect(find.text('Tax Return 2025'), findsNothing);
  });

  testWidgets('shows empty states for active and expired filters', (
    tester,
  ) async {
    await _openOverview(tester, instance);

    expect(find.text('No shared documents'), findsOneWidget);

    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();

    expect(find.text('No expired links'), findsOneWidget);
  });

  testWidgets('tapping a row opens the Document detail screen', (tester) async {
    instance.shareLinkRecords = [_link(id: 1, documentId: 1)];

    await _openOverview(tester, instance);
    await tester.tap(find.text('Tax Return 2025'));
    await tester.pumpAndSettle();

    expect(find.text('Tax Return 2025'), findsWidgets);
    expect(find.byTooltip('More actions'), findsOneWidget);
  });

  testWidgets('copies and shares an active link, and disables both when '
      'expired', (tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final share = FakeShareService();
    instance.shareLinkRecords = [
      _link(id: 1, documentId: 1),
      _link(id: 2, documentId: 2, expired: true),
    ];

    await _openOverview(tester, instance, share: share);
    await _runLinkAction(tester, 'Copy link');
    expect(copied, 'https://fake.instance/share/link1');
    expect(find.text('Link copied.'), findsOneWidget);

    await _runLinkAction(tester, 'Share link');
    expect(share.sharedTexts, ['https://fake.instance/share/link1']);

    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();
    copied = null;
    await tester.tap(find.byTooltip('Link actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    await tester.tap(find.text('Share link'));
    await tester.pumpAndSettle();
    expect(share.sharedTexts, hasLength(1));
  });

  testWidgets('revokes a link after confirmation and cancels cleanly', (
    tester,
  ) async {
    instance.shareLinkRecords = [_link(id: 1, documentId: 1)];

    await _openOverview(tester, instance);

    await _runLinkAction(tester, 'Revoke');
    expect(find.text('Revoke link?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(instance.shareLinkRecords, hasLength(1));

    await _runLinkAction(tester, 'Revoke');
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();

    expect(instance.shareLinkRecords, isEmpty);
    expect(find.text('No shared documents'), findsOneWidget);
    expect(find.text('Link revoked.'), findsOneWidget);
  });

  testWidgets('loads the next page when scrolling to the end', (tester) async {
    instance
      ..documents = [
        for (var i = 1; i <= 5; i++)
          FakeDocument(i, title: 'Shared Doc $i', libraryId: 1),
      ]
      ..shareLinkRecords = [
        for (var i = 1; i <= 5; i++) _link(id: i, documentId: i),
      ];

    await _openOverview(
      tester,
      instance,
      overrides: [shareLinksPageSizeProvider.overrideWithValue(2)],
    );

    expect(find.text('Shared Doc 1'), findsOneWidget);
    expect(find.text('Shared Doc 2'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Shared Doc 5'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Shared Doc 5'), findsOneWidget);
  });

  testWidgets('stays in sync with the Document Share links sheet', (
    tester,
  ) async {
    tester.view.physicalSize = Size(
      tester.view.physicalSize.width,
      tester.view.physicalSize.height * 4,
    );
    addTearDown(tester.view.resetPhysicalSize);
    instance.shareLinkRecords = [_link(id: 100, documentId: 1)];

    await _openOverview(tester, instance);
    expect(find.text('Tax Return 2025'), findsOneWidget);

    // Open the Document, open its Share links sheet, and create a second link.
    await tester.tap(find.text('Tax Return 2025'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share links'));
    await tester.pumpAndSettle();
    expect(find.text('https://fake.instance/share/link100'), findsOneWidget);

    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();
    expect(find.text('https://fake.instance/share/slug1'), findsOneWidget);

    // Dismiss the sheet by tapping the scrim, then go back to the overview.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Tax Return 2025'), findsNWidgets(2));

    // Revoke the newest link from the overview and verify the sheet reflects it.
    await _runLinkAction(tester, 'Revoke');
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();
    expect(find.text('Tax Return 2025'), findsOneWidget);

    await tester.tap(find.text('Tax Return 2025').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share links'));
    await tester.pumpAndSettle();

    expect(find.text('https://fake.instance/share/slug1'), findsNothing);
    expect(find.text('https://fake.instance/share/link100'), findsOneWidget);

    // Revoke the remaining link in the sheet and verify the overview updates.
    await _runLinkAction(tester, 'Revoke');
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();
    expect(find.text('Not shared'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('No shared documents'), findsOneWidget);
  });

  testWidgets('shows an error state with retry when loading fails', (
    tester,
  ) async {
    var fail = true;
    instance.failRequest = (request) =>
        fail && request.uri.path == '/api/share-links' ? 500 : null;

    await _openOverview(tester, instance);
    expect(find.text('Could not load the links'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('No shared documents'), findsOneWidget);
  });

  test(
    'a Share Link revoked while the next page loads stays revoked',
    () async {
      instance.shareLinkRecords = [
        for (var i = 1; i <= 3; i++) _link(id: i, documentId: 1),
      ];
      final container = testContainer(
        instance: instance,
        store: FakeCredentialStore(_credentials),
        overrides: [shareLinksPageSizeProvider.overrideWithValue(2)],
      );
      await container.read(connectionControllerProvider.future);
      final provider = shareLinksOverviewProvider(ShareLinksFilter.active);
      container.listen(provider, (_, _) {});
      final first = await container.read(provider.future);
      final pageGate = Completer<void>();
      instance.holdRequest = (request) =>
          request.method == 'GET' && request.uri.path == '/api/share-links'
          ? pageGate.future
          : null;
      final overview = container.read(provider.notifier);
      final loading = overview.loadMore();

      await overview.revoke(first.items.firstWhere((link) => link.id == 2));
      pageGate.complete();
      await loading;

      expect(
        [for (final link in container.read(provider).value!.items) link.id],
        [1, 3],
      );
    },
  );
}
