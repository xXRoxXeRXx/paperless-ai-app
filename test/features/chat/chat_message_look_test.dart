import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/accent_controller.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_brand.dart';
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
  testWidgets('a question sits in a primary container bubble of the picked '
      'accent', (tester) async {
    _useLightMode(tester);
    final instance = FakeInstance()
      ..chatChunks = [FakeSse.delta('Yes.'), FakeSse.done()];
    await openArchiveChat(tester, instance);
    await _pickAccent(tester, AppAccent.ocean);

    await sendChatQuestion(tester, 'Is it paid?');
    await tester.pumpAndSettle();

    final question = find.text('Is it paid?');
    final colors = Theme.of(tester.element(question)).colorScheme;
    expect(
      tester.widget<Text>(question).style?.color,
      colors.onPrimaryContainer,
    );
    final bubble = tester.widget<DecoratedBox>(
      find.ancestor(of: question, matching: find.byType(DecoratedBox)).first,
    );
    expect((bubble.decoration as BoxDecoration).color, colors.primaryContainer);
    expect(colors.primaryContainer, isNot(AppAccent.ocean.light.accent));
  });

  testWidgets('an answer is plain text on the surface, started by the AI '
      'mark, already while it is being thought about', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await openArchiveChat(tester, instance);
    Finder inChat(Finder f) =>
        find.descendant(of: find.byType(ChatConversationView), matching: f);
    await sendChatQuestion(tester, 'Is it paid?');
    expect(inChat(find.byType(AppAiMark)), findsOneWidget);
    expect(find.bySemanticsLabel('Thinking'), findsOneWidget);

    stream
      ..add(FakeSse.delta('Yes.'))
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(inChat(find.byType(AppAiMark)), findsOneWidget);
    expect(inChat(find.text('Paperless-AI')), findsNothing);
    final answer = find.text('Yes.', findRichText: true);
    expect(
      find.ancestor(of: answer, matching: find.byType(Card)),
      findsNothing,
    );
  });

  group('while the Instance thinks', () {
    Future<StreamController<String>> askAndWait(WidgetTester tester) async {
      final stream = StreamController<String>();
      final instance = FakeInstance()..chatStream = stream;
      await openArchiveChat(tester, instance);
      await sendChatQuestion(tester, 'Is it paid?');
      return stream;
    }

    testWidgets('its dots keep moving until text arrives', (tester) async {
      final semantics = tester.ensureSemantics();
      final stream = await askAndWait(tester);

      expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
      await tester.pump(AppMotionTokens.pulse);
      expect(tester.hasRunningAnimations, isTrue);

      stream
        ..add(FakeSse.done())
        ..close();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Thinking'), findsNothing);
      semantics.dispose();
    });

    testWidgets('its dots hold still when the device asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final semantics = tester.ensureSemantics();
      final stream = await askAndWait(tester);
      await tester.pump(AppMotionTokens.pulse);

      expect(find.bySemanticsLabel('Thinking'), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      await stream.close();
      await tester.pumpAndSettle();
      semantics.dispose();
    });
  });

  testWidgets('a cited Source is a chip that says it shows the Source', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources(const [
          FakeSemanticSource(8, title: 'Water bill', score: 0.81),
        ]),
        FakeSse.delta('You paid 40 EUR [1].'),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    final chip = find.ancestor(
      of: find.text('Water bill'),
      matching: find.byType(ActionChip),
    );
    expect(chip, findsOneWidget);
    expect(
      tester.getSemantics(find.text('Water bill')),
      isSemantics(isButton: true, hasTapAction: true, onTapHint: 'Show source'),
    );
    semantics.dispose();
  });

  testWidgets('the Sources under an answer are one line of chips that '
      'swipes sideways, the first in line with the answer text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    const titles = [
      'Water bill for the second quarter of the year',
      'Electricity contract with the municipal utility',
      'Insurance policy renewal notice',
    ];
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.sources([
          for (final (index, title) in titles.indexed)
            FakeSemanticSource(index + 1, title: title, score: 0.8),
        ]),
        FakeSse.delta('You paid 40 EUR [1].'),
        FakeSse.done(),
      ];
    await openArchiveChat(tester, instance);
    await sendChatQuestion(tester, 'What did I pay?');
    await tester.pumpAndSettle();

    Finder chip(String title) =>
        find.ancestor(of: find.text(title), matching: find.byType(ActionChip));
    final first = tester.getRect(chip(titles.first));
    for (final title in titles) {
      final rect = tester.getRect(chip(title));
      expect(rect.top, first.top, reason: '$title on the first line');
      expect(rect.width, lessThanOrEqualTo(AppSizeTokens.chipMaxWidth));
    }
    // The answer starts at its AI mark.
    final answer = find.descendant(
      of: find.byType(ChatConversationView),
      matching: find.byType(AppAiMark),
    );
    expect(first.left, tester.getTopLeft(answer).dx);
    final last = chip(titles.last);
    expect(tester.getRect(last).left, greaterThan(400));

    await tester.drag(chip(titles.first), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(chip(titles.first)).left, lessThan(first.left));
    expect(tester.getRect(last).right, lessThanOrEqualTo(400));
  });

  group('a chat that cannot be used is marked as not available', () {
    Future<void> loseChatPermission(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
    }) async {
      final instance = FakeInstance();
      await openArchiveChat(tester, instance, locale: locale);
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
      await sendChatQuestion(tester, 'q');
      await tester.pumpAndSettle();
    }

    testWidgets('with the reason below', (tester) async {
      await loseChatPermission(tester);

      expect(find.text('Not available'), findsOneWidget);
      expect(
        find.text('Your API Key lacks the chat permission.'),
        findsOneWidget,
      );
    });

    testWidgets('in German', (tester) async {
      await loseChatPermission(tester, locale: const Locale('de'));

      expect(find.text('Nicht verfügbar'), findsOneWidget);
    });
  });
}
