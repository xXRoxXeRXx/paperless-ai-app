import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/lock/app_lock_settings.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/core/widgets/app_segmented_choice.dart';
import 'package:paperless_ai/features/home/presentation/home_screen.dart';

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
final _cover = find.byKey(const Key('appLock.cover'));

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

final _lockSwitch = find.text('Lock the app');

/// Ends the running app and starts it again on the same device.
Future<void> _restart(
  WidgetTester tester, {
  required FakeDeviceAuthenticator authenticator,
  required FakeAppLockSettingsStore lockSettings,
}) async {
  await tester.pumpWidget(const SizedBox());
  await _start(
    tester,
    authenticator: authenticator,
    lockSettings: lockSettings,
  );
}

/// Scrolls the settings on home to the app lock and taps [finder].
Future<void> _tapInLockSection(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder.hitTestable(),
    200,
    scrollable: find
        .descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  // Lifecycle changes outlive a test on the shared binding.
  tearDown(
    () => TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    ),
  );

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

  testWidgets('turning the lock on asks the device first and keeps it for '
      'the next start', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final lockSettings = FakeAppLockSettingsStore();
    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect(authenticator.prompts, 1);
    expect(lockSettings.settings.enabled, isTrue);
    expect(_lockScreen, findsNothing);

    authenticator.succeeds = false;
    await _restart(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );
    expect(authenticator.prompts, 2);
    expect(_lockScreen, findsOneWidget);
  });

  testWidgets('a cancelled prompt leaves the lock off', (tester) async {
    final lockSettings = FakeAppLockSettingsStore();
    await _start(
      tester,
      authenticator: FakeDeviceAuthenticator(succeeds: false),
      lockSettings: lockSettings,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect(lockSettings.settings.enabled, isFalse);
  });

  testWidgets('without biometrics the lock falls back to the device PIN', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator(
      method: UnlockMethod.deviceCredential,
    );
    final lockSettings = FakeAppLockSettingsStore();
    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );

    await _tapInLockSection(tester, _lockSwitch);
    expect(lockSettings.settings.enabled, isTrue);

    authenticator.succeeds = false;
    await _restart(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );
    expect(find.text('Unlock with your device PIN.'), findsOneWidget);
  });

  testWidgets('a device without a screen lock cannot turn the lock on', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator(method: UnlockMethod.none);
    final lockSettings = FakeAppLockSettingsStore();
    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect(lockSettings.settings.enabled, isFalse);
    expect(authenticator.prompts, 0);
    expect(
      find.text('Set up a screen lock on this device first.'),
      findsOneWidget,
    );
  });

  testWidgets('the background time is chosen in settings and kept', (
    tester,
  ) async {
    final lockSettings = FakeAppLockSettingsStore(_locked);
    await _start(tester, lockSettings: lockSettings);

    await _tapInLockSection(tester, find.text('15 min'));

    expect(lockSettings.settings.timeout, const Duration(minutes: 15));
    expect(lockSettings.settings.enabled, isTrue);
  });

  testWidgets('turning the lock off keeps it off on the next start', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator();
    final lockSettings = FakeAppLockSettingsStore(_locked);
    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );

    await _tapInLockSection(tester, _lockSwitch);
    expect(lockSettings.settings.enabled, isFalse);

    await _restart(
      tester,
      authenticator: authenticator,
      lockSettings: lockSettings,
    );
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);
  });

  testWidgets('with the lock on, the app switcher shows a cover instead of '
      'the content', (tester) async {
    await _start(tester, lockSettings: FakeAppLockSettingsStore(_locked));
    expect(_cover, findsNothing);

    // The app switcher opens: the app turns inactive before it hides.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    expect(_cover, findsOneWidget);
    expect(_home, findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(_cover, findsNothing);
    expect(_home, findsOneWidget);
  });

  testWidgets('with the lock off, the app switcher shows the content', (
    tester,
  ) async {
    await _start(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();

    expect(_cover, findsNothing);
    expect(_home, findsOneWidget);
  });

  testWidgets('the system preview of the app is turned off with the lock', (
    tester,
  ) async {
    final privacy = FakeAppSwitcherPrivacy();
    final lockSettings = FakeAppLockSettingsStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(_credentials),
      lockSettings: lockSettings,
      switcherPrivacy: privacy,
    );
    expect(privacy.previewHidden, isFalse);

    await _tapInLockSection(tester, _lockSwitch);
    expect(privacy.previewHidden, isTrue);

    await _tapInLockSection(tester, _lockSwitch);
    expect(privacy.previewHidden, isFalse);

    await tester.pumpWidget(const SizedBox());
    lockSettings.settings = _locked;
    final restarted = FakeAppSwitcherPrivacy();
    await pumpTestApp(
      tester,
      store: FakeCredentialStore(_credentials),
      lockSettings: lockSettings,
      switcherPrivacy: restarted,
    );
    expect(restarted.previewHidden, isTrue);
  });

  testWidgets('a lock whose device screen lock was removed does not lock '
      'the owner out', (tester) async {
    final authenticator = FakeDeviceAuthenticator(method: UnlockMethod.none);

    await _start(
      tester,
      authenticator: authenticator,
      lockSettings: FakeAppLockSettingsStore(_locked),
    );

    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 0);
  });

  for (final locale in const [Locale('en'), Locale('de')]) {
    testWidgets('the background times fit a small phone '
        '(${locale.languageCode})', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpTestApp(
        tester,
        locale: locale,
        store: FakeCredentialStore(_credentials),
        lockSettings: FakeAppLockSettingsStore(_locked),
      );
      await tester.scrollUntilVisible(
        find.byType(AppSegmentedChoice<Duration>).hitTestable(),
        200,
        scrollable: find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );

      expect(tester.takeException(), isNull);
    });
  }
}
