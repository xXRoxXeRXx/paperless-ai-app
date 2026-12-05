import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
