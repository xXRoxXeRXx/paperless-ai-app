import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_shell.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
);

void main() {
  testWidgets('connected users land on Overview with four tabs', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance());

    for (final label in ['Overview', 'Documents', 'Chat', 'Settings']) {
      expect(appShellTab(label), findsOneWidget);
    }
    expect(find.text('You are connected'), findsOneWidget);
  });
}
