import 'package:flutter/widgets.dart' show AppLifecycleState;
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
  FakeClock? clock,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  store: FakeCredentialStore(_credentials),
  authenticator: authenticator,
  lockSettings: lockSettings,
  clock: clock,
);

/// Sends the app to the background as the system does when the user
/// leaves it.
void _leaveApp(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

/// Brings the app back to the foreground.
Future<void> _returnToApp(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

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

  testWidgets('the app locks again only after the chosen time in the '
      'background', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final clock = FakeClock();
    await _start(
      tester,
      authenticator: authenticator,
      clock: clock,
      lockSettings: FakeAppLockSettingsStore(
        const AppLockSettings(enabled: true, timeout: Duration(minutes: 5)),
      ),
    );
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);

    _leaveApp(tester);
    clock.advance(const Duration(minutes: 4));
    await _returnToApp(tester);

    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);

    authenticator.succeeds = false;
    _leaveApp(tester);
    clock.advance(const Duration(minutes: 5));
    await _returnToApp(tester);

    expect(_lockScreen, findsOneWidget);
    expect(_home, findsNothing);
    expect(authenticator.prompts, 2);
  });

  testWidgets('the device PIN screen sending the app to the background does '
      'not lock it again', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final clock = FakeClock();
    // The PIN screen covers the app; it returns once the prompt answered.
    authenticator.whilePrompting = () async {
      _leaveApp(tester);
      clock.advance(const Duration(seconds: 20));
    };

    await _start(
      tester,
      authenticator: authenticator,
      clock: clock,
      lockSettings: FakeAppLockSettingsStore(
        const AppLockSettings(enabled: true, timeout: Duration.zero),
      ),
    );
    await _returnToApp(tester);

    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);
  });
}
