import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

Finder _viewChip(int id) => find.byKey(ValueKey('overview-saved-view-$id'));

void main() {
  group('Paperless-AI', () {
    late FakeInstance instance;

    setUp(() {
      instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Tax notice'),
          FakeDocument(2, title: 'Power bill'),
        ];
    });

    Future<void> openOverview(WidgetTester tester) => pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: instance,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );

    testWidgets('views in the navigation are on the Overview, others not', (
      tester,
    ) async {
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills', inNavigation: true),
        FakeSavedView(id: 2, name: 'Leases'),
        FakeSavedView(
          id: 3,
          name: 'Broken',
          inNavigation: true,
          filter: {
            'cf': ['not text'],
          },
        ),
      ];
      await openOverview(tester);

      expect(_viewChip(1), findsOneWidget);
      expect(_viewChip(2), findsNothing);
      expect(_viewChip(3), findsNothing, reason: 'the app cannot open it');
    });

    testWidgets('without views in the navigation there is no section', (
      tester,
    ) async {
      instance.savedViews = const [FakeSavedView(id: 1, name: 'Leases')];
      await openOverview(tester);

      expect(find.text('Saved views'), findsNothing);
    });

    testWidgets('tapping a view opens it in the Documents tab', (tester) async {
      instance.savedViews = const [
        FakeSavedView(
          id: 1,
          name: 'Bills',
          inNavigation: true,
          filter: {'q': 'bill'},
        ),
      ];
      await openOverview(tester);

      await tester.tap(_viewChip(1));
      await tester.pumpAndSettle();

      expect(find.text('View: Bills'), findsOneWidget);
      expect(find.text('Power bill'), findsOneWidget);
      expect(find.text('Tax notice'), findsNothing);
    });

    testWidgets('pull to refresh shows a view just put in the navigation', (
      tester,
    ) async {
      await openOverview(tester);
      expect(_viewChip(1), findsNothing);
      instance.savedViews = const [
        FakeSavedView(id: 1, name: 'Bills', inNavigation: true),
      ];

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(_viewChip(1), findsOneWidget);
    });
  });

  testWidgets('Paperless-ngx: views in the sidebar are on the Overview', (
    tester,
  ) async {
    final ngx = FakeNgxInstance()
      ..savedViews = const [
        FakeNgxSavedView(id: 1, name: 'Inbox', showInSidebar: true),
        FakeNgxSavedView(id: 2, name: 'Archive'),
      ];
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
          apiKey: FakeNgxInstance.validToken,
          instanceType: InstanceType.paperlessNgx,
        ),
      ),
    );

    expect(_viewChip(1), findsOneWidget);
    expect(_viewChip(2), findsNothing);
  });
}
