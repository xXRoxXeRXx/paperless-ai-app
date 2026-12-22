import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';
import 'package:paperless_ai/core/widgets/app_message_field.dart';

Future<List<String>> _pump(
  WidgetTester tester, {
  bool busy = false,
  VoidCallback? onStop,
}) async {
  final sent = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: AppMessageField(
            hint: 'Ask a question',
            sendTooltip: 'Send',
            stopTooltip: 'Stop',
            busy: busy,
            onSend: sent.add,
            onStop: onStop ?? () {},
          ),
        ),
      ),
    ),
  );
  return sent;
}

void main() {
  testWidgets('the message field is a flat pill like the search bar', (
    tester,
  ) async {
    await _pump(tester);
    final colors = Theme.of(tester.element(find.byType(TextField))).colorScheme;

    final pill = tester.widget<Material>(
      find
          .ancestor(of: find.byType(TextField), matching: find.byType(Material))
          .first,
    );
    expect(pill.color, colors.inputPillSurface);
    expect(pill.elevation, 0);
    // At one line as round as a stadium; the corners stay that round
    // when the field grows.
    final shape = pill.shape! as RoundedRectangleBorder;
    expect(shape.side, BorderSide.none);
    expect(shape.borderRadius, BorderRadius.circular(28));
    expect(AppSizeTokens.searchBar / 2, 28);
    expect(
      tester.getSize(find.byType(AppMessageField)).height,
      greaterThanOrEqualTo(AppSizeTokens.searchBar),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(
      field.style?.fontSize,
      Theme.of(tester.element(find.byType(TextField)))
          .textTheme
          .bodyLarge
          ?.fontSize,
    );
    expect(field.maxLines, 5);
    expect(
      tester.getTopLeft(find.text('Ask a question')).dx -
          tester.getTopLeft(find.byType(AppMessageField)).dx,
      AppSpacingTokens.md,
    );
  });

  testWidgets('a long question at a large text size grows no taller than a '
      'third of the screen above the keyboard and can still be sent', (
    tester,
  ) async {
    const screen = Size(820, 1180);
    const keyboard = 400.0;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = screen;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final sent = await _pump(tester);

    final question =
        '${'Wann beginnt meine Rente? ' * 8}\n'
        '${'Und wie hoch ist sie? ' * 8}\n'
        '${'Was muss ich tun? ' * 4}';
    await tester.enterText(find.byType(TextField), question);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();

    final pill = tester.getRect(find.byType(AppMessageField));
    expect(pill.height, lessThanOrEqualTo((screen.height - keyboard) / 3));
    // The button lies inside the pill, clear of its rounded corners.
    final send = tester.getRect(find.byTooltip('Send'));
    expect(pill.contains(send.topLeft), isTrue);
    expect(pill.contains(send.bottomRight), isTrue);
    expect(send.bottom, lessThanOrEqualTo(pill.bottom - 4));

    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(sent, [question.trim()]);
  });

  testWidgets('send is a filled icon button that sends the trimmed text and '
      'clears the field', (tester) async {
    final sent = await _pump(tester);
    expect(
      find.ancestor(
        of: find.byTooltip('Send'),
        matching: find.byType(IconButton),
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '  Is it paid?  ');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    expect(sent, ['Is it paid?']);
    expect(find.text('  Is it paid?  '), findsNothing);
  });

  testWidgets('send is disabled for empty or whitespace text and enabled once '
      'text is entered', (tester) async {
    final sent = await _pump(tester);

    IconButton sendButton() => tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Send'),
        matching: find.byType(IconButton),
      ),
    );

    expect(sendButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   \n\t  ');
    await tester.pump();
    expect(sendButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    expect(sendButton().onPressed, isNotNull);

    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(sent, ['Hello']);
    expect(sendButton().onPressed, isNull);
  });

  testWidgets('while busy the button stops instead of sending', (tester) async {
    var stopped = 0;
    await _pump(tester, busy: true, onStop: () => stopped++);
    expect(find.byTooltip('Send'), findsNothing);

    await tester.tap(find.byTooltip('Stop'));
    expect(stopped, 1);
  });

  testWidgets('screen readers hear the hint as the name of the field', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    expect(
      tester.getSemantics(find.byType(EditableText)),
      matchesSemantics(
        label: 'Ask a question',
        isTextField: true,
        isMultiline: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the whole pill beside the button is the touch target of the '
      'field', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);

    final pill = tester.getRect(find.byType(AppMessageField));
    final field = tester.getRect(find.byType(TextField));
    expect(field.top, pill.top);
    expect(field.bottom, pill.bottom);
    expect(field.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

    // A tap near the pill's top edge, above the line of text, still
    // focuses the field.
    await tester.tapAt(Offset(field.left + 40, pill.top + 4));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    semantics.dispose();
  });

  testWidgets('a message that is too long is not sent and stays', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppMessageField(
            hint: 'Ask a question',
            sendTooltip: 'Send',
            stopTooltip: 'Stop',
            busy: false,
            onSend: sent.add,
            onStop: () {},
            maxLength: 5,
            tooLongText: (length) => '$length of 5',
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '123456 ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(sent, isEmpty);
    expect(find.text('6 of 5'), findsOneWidget);
    expect(find.text('123456 '), findsOneWidget);

    // Characters count, not UTF-16 code units.
    await tester.enterText(find.byType(TextField), '1234😀');
    await tester.pump();
    expect(find.text('6 of 5'), findsNothing);
    await tester.tap(find.byTooltip('Send'));
    expect(sent, ['1234😀']);
  });
}
