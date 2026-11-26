import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_share_service.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openChat(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
  FakeShareService? share,
  FakeChatHistoryStore? history,
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
    share: share,
    history: history,
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Archiv-Chat' : 'Archive Chat'),
  );
  await tester.pumpAndSettle();
}

/// Asks [question] and lets the scripted answer arrive in full.
Future<void> _ask(
  WidgetTester tester,
  FakeInstance instance,
  String question,
  String answer,
) async {
  instance.chatChunks = [FakeSse.delta(answer), FakeSse.done()];
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

/// Records what the app puts on the system clipboard.
List<String> _recordClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

/// Opens the past Archive Chat that starts with [firstQuestion] after a
/// restart, to see what the history on the device holds.
Future<void> _reopenPastChat(
  WidgetTester tester,
  FakeInstance instance,
  FakeChatHistoryStore history,
  String firstQuestion,
) async {
  await tester.pumpWidget(const SizedBox());
  await _openChat(tester, instance, history: history);
  await tester.tap(find.byTooltip('Past chats'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(firstQuestion));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a completed answer can be copied', (tester) async {
    final copied = _recordClipboard(tester);
    final instance = FakeInstance();
    await _openChat(tester, instance);
    await _ask(tester, instance, 'Water costs?', 'You paid 40 EUR.');

    await tester.tap(find.byTooltip('Copy answer'));
    await tester.pumpAndSettle();

    expect(copied, ['You paid 40 EUR.']);
    expect(find.text('Answer copied'), findsOneWidget);
  });

  testWidgets('a question can be copied with a long press', (tester) async {
    final copied = _recordClipboard(tester);
    final instance = FakeInstance();
    await _openChat(tester, instance);
    await _ask(tester, instance, 'Water costs?', 'You paid 40 EUR.');

    await tester.longPress(find.text('Water costs?'));
    await tester.pumpAndSettle();

    expect(copied, ['Water costs?']);
    expect(find.text('Question copied'), findsOneWidget);
  });

  testWidgets('the actions and confirmations are in German', (tester) async {
    _recordClipboard(tester);
    final instance = FakeInstance();
    await _openChat(tester, instance, locale: const Locale('de'));
    await _ask(tester, instance, 'Wasserkosten?', '40 EUR.');

    expect(find.byTooltip('Antwort teilen'), findsOneWidget);
    expect(find.byTooltip('Antwort neu erzeugen'), findsOneWidget);
    await tester.tap(find.byTooltip('Antwort kopieren'));
    await tester.pumpAndSettle();
    expect(find.text('Antwort kopiert'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Wasserkosten?'));
    await tester.pumpAndSettle();
    expect(find.text('Frage kopiert'), findsOneWidget);
  });

  testWidgets('a stopped answer can be shared as text', (tester) async {
    final share = FakeShareService();
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance, share: share);
    await tester.enterText(find.byType(TextField), 'Tell me everything');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    stream.add(FakeSse.delta('Once upon'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byTooltip('Share answer'), findsNothing);

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Share answer'));
    await tester.pumpAndSettle();

    expect(share.sharedTexts, ['Once upon']);
  });

  testWidgets('an answer stopped before any text offers neither copy nor '
      'share, only regenerate', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await tester.enterText(find.byType(TextField), 'Tell me everything');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    expect(find.text('Stopped'), findsOneWidget);
    expect(find.byTooltip('Copy answer'), findsNothing);
    expect(find.byTooltip('Share answer'), findsNothing);
    expect(find.byTooltip('Regenerate answer'), findsOneWidget);
  });

  testWidgets('regenerating the latest answer asks again with the earlier '
      'turns and replaces it, also in the history on the device', (
    tester,
  ) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await _openChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    await _ask(tester, instance, 'And last year?', '30 EUR.');
    // Only the latest answer can be regenerated.
    expect(find.byTooltip('Regenerate answer'), findsOneWidget);

    instance.chatChunks = [FakeSse.delta('35 EUR.'), FakeSse.done()];
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('30 EUR.', findRichText: true), findsNothing);
    expect(find.text('35 EUR.', findRichText: true), findsOneWidget);

    // After a restart the past chat holds the new answer only.
    await tester.pumpWidget(const SizedBox());
    await _openChat(tester, instance, history: history);
    await tester.tap(find.byTooltip('Past chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Water costs?'));
    await tester.pumpAndSettle();
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('30 EUR.', findRichText: true), findsNothing);
    expect(find.text('35 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('regenerating a stopped answer asks again without it and '
      'replaces it, also in the history on the device', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await _openChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');

    final stream = StreamController<String>();
    instance.chatStream = stream;
    await tester.enterText(find.byType(TextField), 'And last year?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    stream.add(FakeSse.delta('Last year you'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    instance
      ..chatStream = null
      ..chatChunks = [FakeSse.delta('30 EUR.'), FakeSse.done()];
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.text('Last year you', findRichText: true), findsNothing);
    expect(find.text('Stopped'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);

    await _reopenPastChat(tester, instance, history, 'Water costs?');
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.text('Last year you', findRichText: true), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
  });

  testWidgets('regenerating a failed answer asks again without it and '
      'replaces it, also in the history on the device', (tester) async {
    final instance = FakeInstance();
    final history = FakeChatHistoryStore();
    await _openChat(tester, instance, history: history);
    await _ask(tester, instance, 'Water costs?', '40 EUR.');
    instance.chatChunks = [FakeSse.error('Provider overloaded')];
    await tester.enterText(find.byType(TextField), 'And last year?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(
      find.text('The Instance could not answer: Provider overloaded'),
      findsOneWidget,
    );

    instance.chatChunks = [FakeSse.delta('30 EUR.'), FakeSse.done()];
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();

    final sent = instance.requests.last.data as Map<Object?, Object?>;
    expect(sent['question'], 'And last year?');
    expect(sent['history'], [
      {'role': 'user', 'content': 'Water costs?'},
      {'role': 'assistant', 'content': '40 EUR.'},
    ]);
    expect(find.textContaining('could not answer'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);

    await _reopenPastChat(tester, instance, history, 'Water costs?');
    expect(find.text('And last year?'), findsOneWidget);
    expect(find.textContaining('could not answer'), findsNothing);
    expect(find.text('30 EUR.', findRichText: true), findsOneWidget);
  });
}
