import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/connection/connection_value.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/widgets/app_text_placeholder.dart';
import 'package:paperless_ai/features/documents/presentation/document_list_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Which Account is active, standing in for the connection.
class _Account extends Notifier<String> {
  @override
  String build() => 'anna';

  void switchTo(String id) => state = id;
}

final _accountProvider = NotifierProvider<_Account, String>(_Account.new);

void main() {
  group('currentValue', () {
    late Completer<String> next;
    late ProviderContainer container;
    late FutureProvider<String> names;

    setUp(() {
      next = Completer<String>();
      var first = true;
      names = FutureProvider<String>((ref) {
        final account = ref.watch(_accountProvider);
        if (first) {
          first = false;
          return Future.value('names of $account');
        }
        return next.future;
      });
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    test('is dropped while loading for another Account', () async {
      container.listen(names, (_, _) {});
      await container.read(names.future);
      expect(container.read(names).currentValue, 'names of anna');

      container.read(_accountProvider.notifier).switchTo('bob');
      await pumpEventQueue();

      expect(container.read(names).value, 'names of anna');
      expect(container.read(names).currentValue, isNull);

      next.complete('names of bob');
      await container.read(names.future);
      expect(container.read(names).currentValue, 'names of bob');
    });

    test('is kept while refreshing on the same connection', () async {
      container.listen(names, (_, _) {});
      await container.read(names.future);

      container.invalidate(names);
      await pumpEventQueue();

      expect(container.read(names).isLoading, isTrue);
      expect(container.read(names).currentValue, 'names of anna');
    });
  });

  testWidgets('after an Account switch the Document list shows its rows '
      'with placeholders until the names of the new Account are in, never '
      'those of the old one', (tester) async {
    const bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';
    final url = InstanceUrl.parse(FakeInstance.baseUrl);
    final anna = Credentials(url: url, apiKey: FakeInstance.validKey);
    final bob = Credentials(url: url, apiKey: bobKey);
    final instance = FakeInstance()
      ..keys[bobKey] = const FakeApiKey(username: 'bob');
    final store = FakeCredentialStore(anna)
      ..accounts = AccountList(
        accounts: [
          Account(id: 'anna', credentials: anna, username: 'anna'),
          Account(id: 'bob', credentials: bob, username: 'bob'),
        ],
        activeId: 'anna',
      );

    await pumpTestApp(tester, instance: instance, store: store);
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Invoice · Tax'), findsOneWidget);

    // Bob's tags 5 and 7 are others, and their names are still on the way.
    instance.tags = const [
      FakeMetadataItem(5, 'Privacy'),
      FakeMetadataItem(7, 'Travel'),
    ];
    final metadata = Completer<void>();
    instance.holdRequest = (r) =>
        r.uri.path == '/api/metadata' ? metadata.future : null;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount('bob');
    await tester.pumpAndSettle();
    expect(container.read(documentListProvider).isLoading, isFalse);

    // The row shows at once, with placeholders for its correspondent and
    // tags instead of the names of the Account switched from.
    expect(find.text('Invoice ACME 2026-10'), findsOneWidget);
    expect(find.text('Invoice · Tax'), findsNothing);
    expect(find.text('ACME Corp'), findsNothing);
    expect(find.byType(AppTextPlaceholder), findsNWidgets(2));

    metadata.complete();
    await tester.pumpAndSettle();
    expect(find.text('Privacy · Travel'), findsOneWidget);
    expect(find.byType(AppTextPlaceholder), findsNothing);
  });

  testWidgets('the Document list shows its rows without names when the '
      'names fail to load', (tester) async {
    final instance = FakeInstance()
      ..failRequest = (r) => r.uri.path == '/api/metadata' ? 500 : null;

    await pumpTestApp(
      tester,
      instance: instance,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeInstance.baseUrl),
          apiKey: FakeInstance.validKey,
        ),
      ),
    );
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();

    expect(find.text('Invoice ACME 2026-10'), findsOneWidget);
    expect(find.text('Invoice · Tax'), findsNothing);
    expect(find.byType(AppTextPlaceholder), findsNothing);
  });
}
