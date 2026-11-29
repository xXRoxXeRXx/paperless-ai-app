import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/lock/app_lock_settings.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/features/settings/presentation/settings_screen.dart';

import '../../support/app_shell.dart';
import '../../support/fake_app_lock.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_app.dart';

const _locked = AppLockSettings(enabled: true);

final _home = overviewScreen;
final _lockScreen = find.byKey(const Key('appLock.screen'));
final _cover = find.byKey(const Key('appLock.cover'));

const _inactiveNotice =
    'The app lock is inactive until you set up a screen lock on this device.';

/// Starts connected, with the given lock fakes.
Future<void> _start(
  WidgetTester tester, {
  FakeDeviceAuthenticator? authenticator,
  FakePreferenceStore? preferences,
  FakeClock? clock,
  FakeAppSwitcherPrivacy? switcherPrivacy,
}) => pumpTestApp(
  tester,
  locale: const Locale('en'),
  store: FakeCredentialStore(fakeInstanceCredentials),
  authenticator: authenticator,
  preferences: preferences,
  clock: clock,
  switcherPrivacy: switcherPrivacy,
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
  required FakePreferenceStore preferences,
}) async {
  await tester.pumpWidget(const SizedBox());
  await _start(tester, authenticator: authenticator, preferences: preferences);
}

/// Opens Settings, scrolls to the app lock and taps [finder].
Future<void> _tapInLockSection(WidgetTester tester, Finder finder) async {
  if (find.byType(SettingsScreen).evaluate().isEmpty) {
    await openSettings(tester);
  }
  await tester.scrollUntilVisible(
    finder.hitTestable(),
    200,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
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
      preferences: await lockedPreferences(),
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
      preferences: await lockedPreferences(timeout: const Duration(minutes: 5)),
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

  testWidgets('a backwards clock jump in the background locks the app', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator();
    final clock = FakeClock();
    await _start(
      tester,
      authenticator: authenticator,
      clock: clock,
      preferences: await lockedPreferences(timeout: const Duration(minutes: 5)),
    );
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);

    authenticator.succeeds = false;
    _leaveApp(tester);
    clock.advance(-const Duration(minutes: 1));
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
      preferences: await lockedPreferences(timeout: Duration.zero),
    );
    await _returnToApp(tester);

    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);
  });

  testWidgets('turning the lock on asks the device first and keeps it for '
      'the next start', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final preferences = FakePreferenceStore();
    await _start(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect(authenticator.prompts, 1);
    expect((await storedLock(preferences)).enabled, isTrue);
    expect(_lockScreen, findsNothing);

    authenticator.succeeds = false;
    await _restart(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );
    expect(authenticator.prompts, 2);
    expect(_lockScreen, findsOneWidget);
  });

  testWidgets('a cancelled prompt leaves the lock off', (tester) async {
    final preferences = FakePreferenceStore();
    await _start(
      tester,
      authenticator: FakeDeviceAuthenticator(succeeds: false),
      preferences: preferences,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect((await storedLock(preferences)).enabled, isFalse);
  });

  testWidgets('without biometrics the lock falls back to the device PIN', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator(
      method: UnlockMethod.deviceCredential,
    );
    final preferences = FakePreferenceStore();
    await _start(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );

    await _tapInLockSection(tester, _lockSwitch);
    expect((await storedLock(preferences)).enabled, isTrue);

    authenticator.succeeds = false;
    await _restart(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );
    expect(find.text('Unlock with your device PIN.'), findsOneWidget);
  });

  testWidgets('a device without a screen lock cannot turn the lock on', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator(method: UnlockMethod.none);
    final preferences = FakePreferenceStore();
    await _start(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );

    await _tapInLockSection(tester, _lockSwitch);

    expect((await storedLock(preferences)).enabled, isFalse);
    expect(authenticator.prompts, 0);
    expect(
      find.text('Set up a screen lock on this device first.'),
      findsOneWidget,
    );
  });

  testWidgets('the background time is chosen in settings and kept', (
    tester,
  ) async {
    final preferences = await lockedPreferences();
    await _start(tester, preferences: preferences);

    await _tapInLockSection(
      tester,
      find.byTooltip('Change when the app locks again'),
    );
    await tester.tap(find.text('15 min').last);
    await tester.pumpAndSettle();

    expect(
      (await storedLock(preferences)).timeout,
      const Duration(minutes: 15),
    );
    expect((await storedLock(preferences)).enabled, isTrue);
  });

  testWidgets('turning the lock off asks the device first and keeps it off '
      'on the next start', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final preferences = await lockedPreferences();
    await _start(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );

    await _tapInLockSection(tester, _lockSwitch);
    expect(authenticator.prompts, 2);
    expect((await storedLock(preferences)).enabled, isFalse);

    await _restart(
      tester,
      authenticator: authenticator,
      preferences: preferences,
    );
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 2);
  });

  testWidgets('a cancelled prompt when turning the lock off leaves it on', (
    tester,
  ) async {
    final authenticator = FakeDeviceAuthenticator();
    final preferences = await lockedPreferences();
    final privacy = FakeAppSwitcherPrivacy();
    await _start(
      tester,
      authenticator: authenticator,
      preferences: preferences,
      switcherPrivacy: privacy,
    );
    expect(authenticator.prompts, 1);
    expect(privacy.previewHidden, isTrue);

    authenticator.succeeds = false;
    await _tapInLockSection(tester, _lockSwitch);

    expect(authenticator.prompts, 2);
    expect((await storedLock(preferences)).enabled, isTrue);
    expect(privacy.previewHidden, isTrue);
  });

  testWidgets(
    'turning off an inactive lock succeeds without prompting when the device '
    'has no screen lock',
    (tester) async {
      final authenticator = FakeDeviceAuthenticator(method: UnlockMethod.none);
      final preferences = await lockedPreferences();
      await _start(
        tester,
        authenticator: authenticator,
        preferences: preferences,
      );

      await _tapInLockSection(tester, _lockSwitch);

      expect(authenticator.prompts, 0);
      expect((await storedLock(preferences)).enabled, isFalse);
    },
  );

  testWidgets('with the lock on, the app switcher shows a cover instead of '
      'the content', (tester) async {
    await _start(tester, preferences: await lockedPreferences());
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
    final preferences = FakePreferenceStore();
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      store: FakeCredentialStore(fakeInstanceCredentials),
      preferences: preferences,
      switcherPrivacy: privacy,
    );
    expect(privacy.previewHidden, isFalse);

    await _tapInLockSection(tester, _lockSwitch);
    expect(privacy.previewHidden, isTrue);

    await _tapInLockSection(tester, _lockSwitch);
    expect(privacy.previewHidden, isFalse);

    await tester.pumpWidget(const SizedBox());
    await _locked.write(preferences);
    final restarted = FakeAppSwitcherPrivacy();
    await pumpTestApp(
      tester,
      store: FakeCredentialStore(fakeInstanceCredentials),
      preferences: preferences,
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
      preferences: await lockedPreferences(),
    );

    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 0);
  });

  testWidgets('a device screen lock removed while the app runs does not '
      'lock the owner out on return', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final clock = FakeClock();
    await _start(
      tester,
      authenticator: authenticator,
      clock: clock,
      preferences: await lockedPreferences(timeout: const Duration(minutes: 5)),
    );
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);

    authenticator.method = UnlockMethod.none;
    _leaveApp(tester);
    clock.advance(const Duration(minutes: 5));
    await _returnToApp(tester);

    expect(_lockScreen, findsNothing);
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);
    expect(find.text(_inactiveNotice), findsOneWidget);
  });

  testWidgets('on return after the chosen time the content stays hidden '
      'while the device is asked for its screen lock', (tester) async {
    final authenticator = FakeDeviceAuthenticator();
    final clock = FakeClock();
    await _start(
      tester,
      authenticator: authenticator,
      clock: clock,
      preferences: await lockedPreferences(timeout: const Duration(minutes: 5)),
    );
    expect(authenticator.prompts, 1);

    final answer = Completer<UnlockMethod>();
    authenticator.pendingAvailable = answer;
    _leaveApp(tester);
    clock.advance(const Duration(minutes: 5));
    await _returnToApp(tester);

    expect(_lockScreen, findsOneWidget);
    expect(_home, findsNothing);
    expect(authenticator.prompts, 1);

    answer.complete(UnlockMethod.none);
    await tester.pumpAndSettle();

    expect(_lockScreen, findsNothing);
    expect(_home, findsOneWidget);
    expect(authenticator.prompts, 1);
    expect(find.text(_inactiveNotice), findsOneWidget);
  });

  testWidgets('a lock whose device screen lock was removed says it is '
      'inactive, on start and in settings', (tester) async {
    await _start(
      tester,
      authenticator: FakeDeviceAuthenticator(method: UnlockMethod.none),
      preferences: await lockedPreferences(),
    );

    expect(find.text(_inactiveNotice), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text(_inactiveNotice), findsNothing);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text(_inactiveNotice),
      200,
      scrollable: find.byType(Scrollable).last,
    );

    expect(find.text(_inactiveNotice), findsOneWidget);
  });
}
