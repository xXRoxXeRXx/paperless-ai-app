import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openChat(WidgetTester tester, FakeInstance instance) async {
  await pumpTestApp(
    tester,
    locale: const Locale('en'),
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(find.text('Archive Chat'));
  await tester.pumpAndSettle();
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _arrive(tester);
}

Future<void> _arrive(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// The bottom edge of the conversation: the top of the message field.
double _conversationBottom(WidgetTester tester) =>
    tester.getTopLeft(find.byType(TextField)).dy;

void main() {
  testWidgets('a short conversation starts at the top, not at the bottom', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);

    await _ask(tester, 'Where is my lease?');
    await tester.pumpAndSettle();

    final question = tester.getTopLeft(find.text('Where is my lease?')).dy;
    final answer = tester
        .getTopLeft(
          find.text('No Document mentions that.', findRichText: true),
        )
        .dy;
    expect(question, lessThan(answer));
    // Right under the app bar, far from the message field.
    expect(question, lessThan(_conversationBottom(tester) / 2));
  });
}
