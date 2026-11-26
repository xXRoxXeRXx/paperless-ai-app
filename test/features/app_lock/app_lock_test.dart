import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/lock/app_lock_settings.dart';

import '../../support/fake_app_lock.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

const _locked = AppLockSettings(enabled: true);

final _home = find.text('You are connected');
final _lockScreen = find.byKey(const Key('appLock.screen'));

/// Starts connected, with the given lock fakes.
Future<void> _start(
  WidgetTester tester, {
  FakeDeviceAuthenticator? authenticator,
  FakeAppLockSettingsStore? lockSettings,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  store: FakeCredentialStore(_credentials),
  authenticator: authenticator,
  lockSettings: lockSettings,
);

void main() {
  testWidgets('the lock is off by default: the app opens without asking', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator();

    await _start(tester, authenticator: authenticator);

    expect(_home, findsOneWidget);
    expect(_lockScreen, findsNothing);
    expect(authenticator.prompts, 0);
  });

  testWidgets('with the lock on, the app asks on start and shows nothing '
      'until confirmed', (tester) async {
    final authenticator = FakeDeviceAuthenticator(succeeds: false);

    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: FakeAppLockSettingsStore(_locked),
    );

    expect(authenticator.prompts, 1);
    expect(_lockScreen, findsOneWidget);
    expect(_home, findsNothing);

    authenticator.succeeds = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(authenticator.prompts, 2);
    expect(_lockScreen, findsNothing);
    expect(_home, findsOneWidget);
  });
}
