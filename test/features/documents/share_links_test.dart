import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// A Share Link of Document 42 as the Instance lists it.
Map<String, Object?> _link({
  required int id,
  int? expiresAt = 1733404800000,
  bool expired = false,
  String fileVersion = 'archive',
  int downloads = 0,
  int? lastAccessAt,
}) => {
  'id': id,
  'documentId': 42,
  'url': 'https://fake.instance/share/link$id',
  'createdAt': 1732800000000,
  'createdBy': 'alice',
  'expiresAt': expiresAt,
  'expired': expired,
  'fileVersion': fileVersion,
  'downloads': downloads,
  'lastAccessAt': lastAccessAt,
};

/// Opens Document 42 from the list, on a surface tall enough that the
/// sheet lays out all its rows at once.
Future<void> _openDocument(
  WidgetTester tester,
  FakeInstance instance, {
  FakeShareService? share,
}) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    share: share,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Invoice'));
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
}

Future<void> _openShareLinks(WidgetTester tester) async {
  await _openMenu(tester);
  await tester.tap(textOutsideNavigationBar('Share links'));
  await tester.pumpAndSettle();
}

Future<void> _runLinkAction(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Link actions').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// Picks [choice] from the menu behind the button named [tooltip].
Future<void> _choose(WidgetTester tester, String tooltip, String choice) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
  await tester.tap(find.text(choice).last);
  await tester.pumpAndSettle();
}

void main() {
  late FakeInstance instance;

  setUp(() {
    instance = FakeInstance()
      ..shareLinks = true
      ..documents = const [
        FakeDocument(42, title: 'Invoice', hasArchive: true),
      ];
  });

  group('the Share links action', () {
    testWidgets('is offered for a Document in a writable Library', (
      tester,
    ) async {
      await _openDocument(tester, instance);
      await _openMenu(tester);

      expect(textOutsideNavigationBar('Share links'), findsOneWidget);
    });

    testWidgets('is hidden when the Instance does not offer share links', (
      tester,
    ) async {
      instance.shareLinks = null;
      await _openDocument(tester, instance);
      await _openMenu(tester);

      expect(textOutsideNavigationBar('Share links'), findsNothing);
    });

    testWidgets('is hidden for a Document in a read-only Library', (
      tester,
    ) async {
      instance.documents = const [
        FakeDocument(42, title: 'Invoice', libraryId: 3),
      ];
      await _openDocument(tester, instance);
      await _openMenu(tester);

      expect(textOutsideNavigationBar('Share links'), findsNothing);
    });
  });

  testWidgets('a Document without links says it is not shared', (tester) async {
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    expect(find.text('Not shared'), findsOneWidget);
  });

  testWidgets('creates a link valid for 7 days of the archived PDF by '
      'default', (tester) async {
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    expect(find.text('7 days'), findsOneWidget);
    expect(find.text('Archived PDF'), findsOneWidget);
    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();

    expect(instance.shareLinkRequests.single, {
      'expiresInDays': 7,
      'fileVersion': 'archive',
    });
    expect(find.text('Not shared'), findsNothing);
    expect(find.text('https://fake.instance/share/slug1'), findsOneWidget);
    expect(find.textContaining('Valid until Dec 8, 2026'), findsOneWidget);
    expect(find.text('Link created.'), findsOneWidget);
  });

  testWidgets('creates a link to the original file valid until revoked', (
    tester,
  ) async {
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    await _choose(tester, 'Choose how long the link works', 'Until revoked');
    await _choose(tester, 'Choose the file', 'Original file');
    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();

    expect(instance.shareLinkRequests.single, {
      'expiresAt': null,
      'fileVersion': 'original',
    });
    expect(
      find.textContaining('Valid until revoked · Original file'),
      findsOneWidget,
    );
  });

  testWidgets('offers no file choice without an archived PDF', (tester) async {
    instance.documents = const [FakeDocument(42, title: 'Invoice')];
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    expect(find.text('Archived PDF'), findsNothing);
    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();

    expect(
      (instance.shareLinkRequests.single! as Map)['fileVersion'],
      'archive',
    );
  });

  testWidgets('says why creating failed', (tester) async {
    await _openDocument(tester, instance);
    await _openShareLinks(tester);
    instance.shareLinks = false;

    await tester.tap(find.text('Create link'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not create the link'), findsOneWidget);
    expect(find.text('Not shared'), findsOneWidget);
  });

  testWidgets('lists each link with its status, downloads and creator', (
    tester,
  ) async {
    instance.shareLinkRecords = [
      _link(
        id: 1,
        downloads: 2,
        lastAccessAt: 1732790000000,
        fileVersion: 'original',
      ),
      _link(id: 2, expired: true),
    ];
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    expect(find.text('https://fake.instance/share/link1'), findsOneWidget);
    expect(
      find.textContaining('Valid until Dec 5, 2024 · Original file'),
      findsOneWidget,
    );
    expect(
      find.textContaining('2 downloads · last opened Nov 28, 2024'),
      findsOneWidget,
    );
    expect(find.textContaining('Created by alice'), findsNWidgets(2));
    expect(find.textContaining('Expired'), findsOneWidget);
  });

  testWidgets('copies a link', (tester) async {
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
    instance.shareLinkRecords = [_link(id: 1)];
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    await _runLinkAction(tester, 'Copy link');

    expect(copied, 'https://fake.instance/share/link1');
    expect(find.text('Link copied.'), findsOneWidget);
  });

  testWidgets('shares a link through the share sheet', (tester) async {
    final share = FakeShareService();
    instance.shareLinkRecords = [_link(id: 1)];
    await _openDocument(tester, instance, share: share);
    await _openShareLinks(tester);

    await _runLinkAction(tester, 'Share link');

    expect(share.sharedTexts, ['https://fake.instance/share/link1']);
  });

  testWidgets('an expired link can be neither copied nor shared', (
    tester,
  ) async {
    final share = FakeShareService();
    instance.shareLinkRecords = [_link(id: 1, expired: true)];
    await _openDocument(tester, instance, share: share);
    await _openShareLinks(tester);

    await _runLinkAction(tester, 'Share link');

    expect(share.sharedTexts, isEmpty);
  });

  testWidgets('revokes a link after confirmation', (tester) async {
    instance.shareLinkRecords = [_link(id: 1)];
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    await _runLinkAction(tester, 'Revoke');
    expect(find.text('Revoke link?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(instance.shareLinkRecords, hasLength(1));

    await _runLinkAction(tester, 'Revoke');
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();

    expect(instance.shareLinkRecords, isEmpty);
    expect(find.text('Not shared'), findsOneWidget);
    expect(find.text('Link revoked.'), findsOneWidget);
  });

  testWidgets('a list that fails to load can be tried again', (tester) async {
    var fail = true;
    instance.failRequest = (request) =>
        fail && request.uri.path.endsWith('/share-links') ? 500 : null;
    await _openDocument(tester, instance);
    await _openShareLinks(tester);

    expect(find.text('Could not load the links'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Not shared'), findsOneWidget);
  });
}
