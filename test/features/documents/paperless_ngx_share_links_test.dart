import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

FakeNgxUser _userWith(Set<String> permissions) => FakeNgxUser(
  id: 3,
  username: FakeNgxInstance.validUsername,
  password: FakeNgxInstance.validPassword,
  token: FakeNgxInstance.validToken,
  permissions: permissions,
);

const _documentPermissions = {
  'documents.view_document',
  'documents.change_document',
};

FakeNgxInstance _instance() => FakeNgxInstance()
  ..documents = [
    FakeNgxDocument(id: 1, title: 'Invoice'),
    FakeNgxDocument(id: 2, title: 'Locked', userCanChange: false),
  ]
  ..shareLinks = const [
    FakeNgxShareLink(
      id: 1,
      document: 1,
      slug: 'old1',
      created: '2025-01-01T10:00:00Z',
      expiration: '2025-02-01T10:00:00Z',
    ),
    FakeNgxShareLink(
      id: 2,
      document: 1,
      slug: 'live2',
      created: '2026-11-01T10:00:00Z',
    ),
  ];

Future<void> _pump(WidgetTester tester, FakeNgxInstance ngx) async {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    tester.view.physicalSize.height * 4,
  );
  addTearDown(tester.view.resetPhysicalSize);
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    httpAdapter: ngx,
    store: FakeCredentialStore(_credentials),
  );
}

Future<void> _openDocument(
  WidgetTester tester,
  FakeNgxInstance ngx,
  String title,
) async {
  await _pump(tester, ngx);
  await tester.tap(find.text('Documents'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('More actions'));
  await tester.pumpAndSettle();
}

Future<void> _openOverview(WidgetTester tester, FakeNgxInstance ngx) async {
  await _pump(tester, ngx);
  await openTab(tester, 'Share links');
}

/// The Share links action of the open Document, not the Share links tab.
final _shareLinksAction = find.byElementPredicate(
  (element) =>
      element.widget is Text &&
      (element.widget as Text).data == 'Share links' &&
      element.findAncestorWidgetOfExactType<NavigationBar>() == null,
);

Future<void> _runLinkAction(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Link actions').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  group('per Document', () {
    testWidgets('lists the working links without download counts', (
      tester,
    ) async {
      await _openDocument(tester, _instance(), 'Invoice');
      await tester.tap(_shareLinksAction);
      await tester.pumpAndSettle();

      expect(
        find.text('${FakeNgxInstance.baseUrl}/share/live2'),
        findsOneWidget,
      );
      expect(find.textContaining('/share/old1'), findsNothing);
      expect(find.textContaining('Valid until revoked'), findsOneWidget);
      expect(find.textContaining('download'), findsNothing);
    });

    testWidgets('creates a link', (tester) async {
      final ngx = _instance();
      await _openDocument(tester, ngx, 'Invoice');
      await tester.tap(_shareLinksAction);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create link'));
      await tester.pumpAndSettle();

      final body = ngx.requests.lastWhere((r) => r.method == 'POST').data;
      expect((body as Map)['document'], 1);
      expect(body['expiration'], isA<String>());
      expect(find.text('Link created.'), findsOneWidget);
      expect(ngx.shareLinks, hasLength(3));
    });

    testWidgets('revokes a link', (tester) async {
      final ngx = _instance();
      await _openDocument(tester, ngx, 'Invoice');
      await tester.tap(_shareLinksAction);
      await tester.pumpAndSettle();

      await _runLinkAction(tester, 'Revoke');
      await tester.tap(find.text('Revoke').last);
      await tester.pumpAndSettle();

      expect(find.text('Link revoked.'), findsOneWidget);
      expect(ngx.shareLinks.map((l) => l.id), [1]);
    });

    testWidgets('a Document the user may not change offers no links', (
      tester,
    ) async {
      await _openDocument(tester, _instance(), 'Locked');

      expect(_shareLinksAction, findsNothing);
    });

    testWidgets('without the add permission there are no links', (
      tester,
    ) async {
      final ngx = _instance()
        ..users[0] = _userWith({
          ..._documentPermissions,
          'documents.view_sharelink',
        });
      await _openDocument(tester, ngx, 'Invoice');

      expect(_shareLinksAction, findsNothing);
    });

    testWidgets('without the delete permission links cannot be revoked', (
      tester,
    ) async {
      final ngx = _instance()
        ..users[0] = _userWith({
          ..._documentPermissions,
          'documents.view_sharelink',
          'documents.add_sharelink',
        });
      await _openDocument(tester, ngx, 'Invoice');
      await tester.tap(_shareLinksAction);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Link actions'));
      await tester.pumpAndSettle();
      expect(find.text('Copy link'), findsOneWidget);
      expect(find.text('Revoke'), findsNothing);
    });
  });

  group('overview', () {
    testWidgets('lists active and expired links with Document titles', (
      tester,
    ) async {
      await _openOverview(tester, _instance());

      expect(find.text('Invoice'), findsOneWidget);
      expect(find.textContaining('Valid until revoked'), findsOneWidget);

      await tester.tap(find.text('Expired'));
      await tester.pumpAndSettle();
      expect(find.text('Invoice'), findsOneWidget);
      expect(find.textContaining('Valid until revoked'), findsNothing);
    });

    testWidgets('needs only the view permission', (tester) async {
      final ngx = _instance()
        ..users[0] = _userWith({
          'documents.view_document',
          'documents.view_sharelink',
        });
      await _openOverview(tester, ngx);

      expect(find.text('Invoice'), findsOneWidget);
      await tester.tap(find.byTooltip('Link actions'));
      await tester.pumpAndSettle();
      expect(find.text('Revoke'), findsNothing);
    });

    testWidgets('without the view permission the tab explains why', (
      tester,
    ) async {
      final ngx = _instance()..users[0] = _userWith(_documentPermissions);
      await _openOverview(tester, ngx);

      expect(
        find.text(
          lookupAppLocalizations(const Locale('en'))
              .shareLinksOverviewUnavailable,
        ),
        findsOneWidget,
      );
      expect(find.text('Invoice'), findsNothing);
    });
  });
}
