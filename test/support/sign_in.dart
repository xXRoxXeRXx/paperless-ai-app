import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/connection/instance_sign_in_provider.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_sign_in.dart';

import 'fake_instance.dart';

/// Signs in to the [FakeInstance] with its valid username and password,
/// from the start screen.
Future<void> signInFromStart(WidgetTester tester) async {
  await tester.tap(find.text('Connect to an Instance'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Instance URL'),
    FakeInstance.baseUrl,
  );
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Username'),
    FakeInstance.validUsername,
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Password'),
    FakeInstance.validPassword,
  );
  final signInButton = find.widgetWithText(FilledButton, 'Sign in');
  await tester.ensureVisible(signInButton);
  await tester.pumpAndSettle();
  await tester.tap(signInButton);
  await tester.pumpAndSettle();
}

/// Signs out of the active Account from Accounts → Instance, confirming the
/// prompt.
Future<void> signOutFromAccounts(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Accounts'));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.chevron_right));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Sign out'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
  await tester.pumpAndSettle();
}

/// Signs in to the Instance reached with [settings] with username and
/// password, without the UI, and connects unless it asks for a two-factor
/// code.
Future<SignInOutcome> signInWithPassword(
  ProviderContainer container, {
  required ConnectionSettings settings,
  required String username,
  required String password,
  InstanceType type = InstanceType.paperlessAi,
}) async {
  final outcome = await container
      .read(instanceSignInProvider)(type, settings)
      .withPassword(username: username, password: password);
  if (outcome case SignedIn(:final credentials)) {
    await container
        .read(connectionControllerProvider.notifier)
        .connect(credentials);
  }
  return outcome;
}

/// Finishes [signInWithPassword] with the two-factor [code] and connects.
Future<void> verifyTwoFactorCode(
  ProviderContainer container, {
  required ConnectionSettings settings,
  required TwoFactorChallenge challenge,
  required String code,
  InstanceType type = InstanceType.paperlessAi,
}) async {
  final credentials = await container
      .read(instanceSignInProvider)(type, settings)
      .verifyTwoFactor(challenge, code);
  await container
      .read(connectionControllerProvider.notifier)
      .connect(credentials);
}
