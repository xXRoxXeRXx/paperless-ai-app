import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/launch/pending_launch.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

const _scan = ShortcutLaunch(AppShortcut.scanPaper);
const _bobKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

/// Anna (active) and Bob, at the same Instance.
FakeCredentialStore _twoAccounts() {
  final url = InstanceUrl.parse(FakeInstance.baseUrl);
  return FakeCredentialStore()
    ..accounts = AccountList(
      accounts: [
        Account(
          id: 'a1',
          credentials: Credentials(url: url, apiKey: FakeInstance.validKey),
        ),
        Account(
          id: 'b2',
          credentials: Credentials(url: url, apiKey: _bobKey),
        ),
      ],
      activeId: 'a1',
    );
}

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
      final container = testContainer(store: _twoAccounts());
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
}
