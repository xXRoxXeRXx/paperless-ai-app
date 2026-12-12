import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_keyboard_aware_form.dart';

const _screen = Size(400, 700);
const _keyboard = 300.0;

const _first = Key('first');
const _second = Key('second');
const _action = Key('action');

/// A page whose form starts low, under where the keyboard opens, with
/// [gap] between the second field and the action.
Future<ScrollController> _pumpForm(
  WidgetTester tester, {
  double gap = 24,
  bool disableAnimations = false,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = _screen;
  addTearDown(tester.view.reset);
  final controller = ScrollController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          controller: controller,
          child: Column(
            children: [
              const SizedBox(height: 300),
              AppKeyboardAwareForm(
                child: Column(
                  children: [
                    const TextField(
                      key: _first,
                      decoration: InputDecoration(labelText: 'First'),
                    ),
                    const TextField(
                      key: _second,
                      decoration: InputDecoration(labelText: 'Second'),
                    ),
                    SizedBox(height: gap),
                    AppKeyboardAwareFormAction(
                      child: FilledButton(
                        key: _action,
                        onPressed: () {},
                        child: const Text('Send'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 400),
            ],
          ),
        ),
      ),
    ),
  );
  return controller;
}

Future<void> _openKeyboard(WidgetTester tester) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  await tester.pumpAndSettle();
}

/// Whether [finder] lies wholly between the top of the page and the
/// keyboard.
bool _visible(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  return rect.top >= 0 && rect.bottom <= _screen.height - _keyboard;
}

void main() {
  testWidgets('keeps the focused field and the action above the keyboard', (
    tester,
  ) async {
    await _pumpForm(tester);
    await tester.showKeyboard(find.byKey(_first));
    await _openKeyboard(tester);

    expect(_visible(tester, find.byKey(_first)), isTrue);
    expect(_visible(tester, find.byKey(_second)), isTrue);
    expect(_visible(tester, find.byKey(_action)), isTrue);
  });

  testWidgets('scrolls again when the focus moves to the next field', (
    tester,
  ) async {
    final controller = await _pumpForm(tester);
    await tester.showKeyboard(find.byKey(_first));
    await _openKeyboard(tester);
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(_visible(tester, find.byKey(_action)), isFalse);

    await tester.showKeyboard(find.byKey(_second));
    await tester.pumpAndSettle();

    expect(_visible(tester, find.byKey(_second)), isTrue);
    expect(_visible(tester, find.byKey(_action)), isTrue);
  });

  testWidgets('puts the field at the top when the action does not fit too', (
    tester,
  ) async {
    await _pumpForm(tester, gap: 600);
    await tester.showKeyboard(find.byKey(_first));
    await _openKeyboard(tester);

    expect(_visible(tester, find.byKey(_first)), isTrue);
    expect(tester.getRect(find.byKey(_first)).top, lessThan(40));
  });

  testWidgets('jumps without animation when animations are off', (
    tester,
  ) async {
    await _pumpForm(tester, disableAnimations: true);
    await tester.showKeyboard(find.byKey(_first));
    await _openKeyboard(tester);

    expect(_visible(tester, find.byKey(_action)), isTrue);
  });

  testWidgets('leaves the page where it is without a focused field', (
    tester,
  ) async {
    final controller = await _pumpForm(tester);
    await _openKeyboard(tester);

    expect(controller.offset, 0);
  });
}
