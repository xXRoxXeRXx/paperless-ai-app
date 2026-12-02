import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/launch/pending_launch.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

import '../../support/fake_credential_store.dart';
import '../../support/test_container.dart';

const _scan = ShortcutLaunch(AppShortcut.scanPaper);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a target that comes in while the app starts waits for the '
      'connection and is handed out once', () async {
    final container = testContainer(
      store: FakeCredentialStore(fakeInstanceCredentials),
    );
    final pending = container.read(pendingLaunchProvider.notifier);

    pending.request(_scan);
    await container.read(connectionControllerProvider.future);

    expect(container.read(pendingLaunchProvider), _scan);
    expect(pending.take(), _scan);
    expect(pending.take(), isNull);
  });

  test('without an Account a target is dropped at once', () async {
    final container = testContainer();
    await container.read(connectionControllerProvider.future);

    container.read(pendingLaunchProvider.notifier).request(_scan);

    expect(container.read(pendingLaunchProvider), isNull);
  });

  test('a target that comes in while the app starts is dropped when no '
      'Account is found', () async {
    final container = testContainer();
    container.read(pendingLaunchProvider.notifier).request(_scan);

    await container.read(connectionControllerProvider.future);

    expect(container.read(pendingLaunchProvider), isNull);
  });

  test(
    'a target is dropped when another Account becomes active first',
    () async {
      final container = testContainer(store: twoAccountsStore());
      await container.read(connectionControllerProvider.future);
      container.read(pendingLaunchProvider.notifier).request(_scan);

      await container
          .read(connectionControllerProvider.notifier)
          .switchAccount('b2');

      expect(container.read(pendingLaunchProvider), isNull);
    },
  );

  test('a target is dropped when the user signs out first', () async {
    final container = testContainer(
      store: FakeCredentialStore(fakeInstanceCredentials),
    );
    await container.read(connectionControllerProvider.future);
    container.read(pendingLaunchProvider.notifier).request(_scan);

    await container.read(connectionControllerProvider.notifier).disconnect();

    expect(container.read(pendingLaunchProvider), isNull);
  });

  group('a target for a given Account', () {
    const reminder = ReminderLaunch(documentId: 42);

    test('waits for the app start and is kept when that Account is the '
        'active one', () async {
      final container = testContainer(store: twoAccountsStore());
      container
          .read(pendingLaunchProvider.notifier)
          .request(reminder, accountId: 'a1');

      await container.read(connectionControllerProvider.future);

      expect(container.read(pendingLaunchProvider), reminder);
    });

    test('is dropped when, at the app start, another Account is the active '
        'one', () async {
      final container = testContainer(store: twoAccountsStore());
      container
          .read(pendingLaunchProvider.notifier)
          .request(reminder, accountId: 'b2');

      await container.read(connectionControllerProvider.future);

      expect(container.read(pendingLaunchProvider), isNull);
    });

    test(
      'is dropped at once while another Account is the active one',
      () async {
        final container = testContainer(store: twoAccountsStore());
        await container.read(connectionControllerProvider.future);

        container
            .read(pendingLaunchProvider.notifier)
            .request(reminder, accountId: 'b2');

        expect(container.read(pendingLaunchProvider), isNull);
      },
    );
  });
}
