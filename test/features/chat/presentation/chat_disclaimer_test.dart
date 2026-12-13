import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/presentation/chat_disclaimer.dart';

import '../../../support/archive_chat.dart';
import '../../../support/fake_instance.dart';

const _disclaimer =
    'AI-generated and may contain mistakes. Check important details in the '
    'Sources.';

void main() {
  group('chatDisclaimerPosition', () {
    const question = ChatMessage.question('Is it paid?');

    test('is null without an answer', () {
      expect(chatDisclaimerPosition(const []), isNull);
      expect(chatDisclaimerPosition(const [question]), isNull);
    });

    test('is the latest complete answer', () {
      expect(
        chatDisclaimerPosition(const [
          question,
          ChatMessage.answer(text: 'Yes.', state: AnswerState.complete),
          question,
          ChatMessage.answer(text: 'No.', state: AnswerState.complete),
        ]),
        3,
      );
    });

    test('takes a stopped answer with text', () {
      expect(
        chatDisclaimerPosition(const [
          question,
          ChatMessage.answer(text: 'Ye', state: AnswerState.stopped),
        ]),
        1,
      );
    });

    test('skips a stopped answer without text', () {
      expect(
        chatDisclaimerPosition(const [
          question,
          ChatMessage.answer(text: 'Yes.', state: AnswerState.complete),
          question,
          ChatMessage.answer(state: AnswerState.stopped),
        ]),
        1,
      );
    });

    test('stays under the answer before one that streams or failed', () {
      const earlier = [
        question,
        ChatMessage.answer(text: 'Yes.', state: AnswerState.complete),
        question,
      ];
      expect(
        chatDisclaimerPosition(const [
          ...earlier,
          ChatMessage.answer(text: 'N', state: AnswerState.streaming),
        ]),
        1,
      );
      expect(
        chatDisclaimerPosition(const [
          ...earlier,
          ChatMessage.answer(state: AnswerState.failed),
        ]),
        1,
      );
    });
  });

  testWidgets('shows once, under the latest answer once it has arrived', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'Is it paid?');

    stream.add(FakeSse.delta('Yes.'));
    await tester.pump();
    expect(find.text(_disclaimer), findsNothing);

    stream
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(find.text(_disclaimer), findsOneWidget);
    final disclaimer = tester.widget<Text>(find.text(_disclaimer));
    final theme = Theme.of(tester.element(find.text(_disclaimer)));
    expect(disclaimer.style?.color, theme.colorScheme.onSurfaceVariant);
    expect(
      tester.getTopLeft(find.text(_disclaimer)).dy,
      greaterThan(
        tester.getBottomLeft(find.text('Yes.', findRichText: true)).dy,
      ),
    );

    instance
      ..chatStream = null
      ..chatChunks = [FakeSse.delta('No.'), FakeSse.done()];
    await sendChatQuestion(tester, 'Is it due?');
    await tester.pumpAndSettle();
    expect(find.text(_disclaimer), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(_disclaimer)).dy,
      greaterThan(
        tester.getBottomLeft(find.text('No.', findRichText: true)).dy,
      ),
    );
  });
}
