import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/accent_controller.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/features/chat/presentation/chat_conversation_view.dart';

import '../../support/archive_chat.dart';
import '../../support/fake_instance.dart';

/// Switches the app to [accent], as the user would in the Settings.
Future<void> _pickAccent(WidgetTester tester, AppAccent accent) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ChatConversationView)),
  );
  await container.read(accentControllerProvider.notifier).select(accent);
  await tester.pumpAndSettle();
}

void _useLightMode(WidgetTester tester) {
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

void main() {
  testWidgets('a question sits in a bubble of the picked accent', (
    tester,
  ) async {
    _useLightMode(tester);
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('Yes.'), FakeSse.done()];
    await openArchiveChat(tester, instance);
    await _pickAccent(tester, AppAccent.ocean);

    await sendChatQuestion(tester, 'Is it paid?');
    await tester.pumpAndSettle();

    final ocean = AppAccent.ocean.light;
    final question = find.text('Is it paid?');
    expect(tester.widget<Text>(question).style?.color, ocean.onAccent);
    final bubble = tester.widget<DecoratedBox>(
      find.ancestor(of: question, matching: find.byType(DecoratedBox)).first,
    );
    expect((bubble.decoration as BoxDecoration).color, ocean.accent);
  });

  testWidgets('every answer is headed by the Paperless-AI badge, already '
      'while it is being thought about', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    final badge = find.descendant(
      of: find.byType(ChatConversationView),
      matching: find.text('Paperless-AI'),
    );
    expect(badge, findsNothing);

    await sendChatQuestion(tester, 'Is it paid?');
    expect(badge, findsOneWidget);

    stream
      ..add(FakeSse.delta('Yes.'))
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(badge, findsOneWidget);
  });
}
