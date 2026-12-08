import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/lock/app_switcher_privacy.dart';
import 'package:paperless_ai/core/lock/device_authenticator.dart';
import 'package:paperless_ai/features/app_lock/presentation/app_lock_controller.dart';

import '../../support/fake_app_lock.dart';
import '../../support/fake_preference_store.dart';
import '../../support/test_container.dart';

const _prompt = AuthPrompt(
  reason: 'reason',
  signInTitle: 'title',
  signInHint: 'hint',
  cancelButton: 'cancel',
);

void main() {
  late FakeDeviceAuthenticator authenticator;
  late Completer<void> promptOpen;

  setUp(() {
    promptOpen = Completer<void>();
    authenticator = FakeDeviceAuthenticator()
      ..whilePrompting = () => promptOpen.future;
  });

  Future<AppLockController> controller(FakePreferenceStore preferences) async {
    final container = testContainer(
      preferences: preferences,
      overrides: [
        deviceAuthenticatorProvider.overrideWithValue(authenticator),
        appSwitcherPrivacyProvider.overrideWithValue(FakeAppSwitcherPrivacy()),
      ],
    );
    await container.read(appLockControllerProvider.future);
    return container.read(appLockControllerProvider.notifier);
  }

  test('a second enable while the first prompt is open asks the device '
      'only once', () async {
    final preferences = FakePreferenceStore();
    final lock = await controller(preferences);

    final first = lock.enable(_prompt);
    final second = lock.enable(_prompt);
    await pumpEventQueue();
    promptOpen.complete();

    expect(await first, AppLockEnableResult.enabled);
    expect(await second, AppLockEnableResult.cancelled);
    expect(authenticator.prompts, 1);
    expect((await storedLock(preferences)).enabled, isTrue);
  });

  test('a second disable while the first prompt is open asks the device '
      'only once', () async {
    final preferences = await lockedPreferences();
    final lock = await controller(preferences);

    final first = lock.disable(_prompt);
    final second = lock.disable(_prompt);
    await pumpEventQueue();
    promptOpen.complete();
    await Future.wait([first, second]);

    expect(authenticator.prompts, 1);
    expect((await storedLock(preferences)).enabled, isFalse);
  });
}
