import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_chat_history_store.dart';
import 'fake_credential_store.dart';
import 'fake_instance.dart';
import 'fake_link_opener.dart';
import 'fake_preference_store.dart';
import 'fake_share_service.dart';
import 'test_app.dart';
import 'app_shell.dart';

/// Pumps the app, connected to [instance], and opens Archive Chat in the
/// Chat tab.
Future<void> openArchiveChat(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  FakeShareService? share,
  FakeChatHistoryStore? history,
  FakeLinkOpener? links,
  FakePreferenceStore? preferences,
  List<Override> overrides = const [],
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(fakeInstanceCredentials),
    share: share,
    history: history,
    links: links,
    preferences: preferences,
    overrides: overrides,
  );
  await openTab(tester, 'Chat');
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> sendChatQuestion(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await letAnswerArrive(tester);
}

/// Lets what the Instance has sent of an answer arrive, without waiting
/// for the answer to end.
Future<void> letAnswerArrive(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Opens the past Archive Chat that starts with [firstQuestion] after a
/// restart, to see what the history on the device holds.
Future<void> reopenPastArchiveChat(
  WidgetTester tester,
  FakeInstance instance,
  FakeChatHistoryStore history,
  String firstQuestion,
) async {
  await tester.pumpWidget(const SizedBox());
  await openArchiveChat(tester, instance, history: history);
  await tester.tap(find.byTooltip('Past chats'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(firstQuestion));
  await tester.pumpAndSettle();
}
