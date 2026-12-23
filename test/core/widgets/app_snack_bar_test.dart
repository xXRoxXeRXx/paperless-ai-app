import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_snack_bar.dart';

Future<ScaffoldMessengerState> _pumpMessenger(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: Scaffold()));
  return tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger));
}

void main() {
  testWidgets('showAppSnackBar replaces any active snackbar and wires action', (
    tester,
  ) async {
    late ScaffoldMessengerState messenger;
    var undone = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              messenger = ScaffoldMessenger.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    showAppSnackBar(messenger, 'First message');
    await tester.pump();
    expect(find.text('First message'), findsOneWidget);

    showAppSnackBar(
      messenger,
      'Second message',
      action: SnackBarAction(label: 'Undo', onPressed: () => undone = true),
    );
    await tester.pumpAndSettle();

    expect(find.text('First message'), findsNothing);
    expect(find.text('Second message'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, isTrue);
  });

  testWidgets('showAppSnackBar is a no-op once messenger is unmounted', (
    tester,
  ) async {
    late ScaffoldMessengerState messenger;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              messenger = ScaffoldMessenger.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    expect(() => showAppSnackBar(messenger, 'Ignored'), returnsNormally);
  });

  testWidgets('messages in quick succession leave only the newest', (
    tester,
  ) async {
    final messenger = await _pumpMessenger(tester);

    showAppSnackBar(messenger, 'First message');
    await tester.pumpAndSettle();
    // An action keeps a snackbar open: waiting behind it could be forever.
    showAppSnackBar(
      messenger,
      'Second message',
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    );
    showAppSnackBar(messenger, 'Third message');
    await tester.pumpAndSettle();

    expect(find.text('First message'), findsNothing);
    expect(find.text('Second message'), findsNothing);
    expect(find.text('Third message'), findsOneWidget);
  });

  testWidgets('waitForCurrent shows the message after the current one', (
    tester,
  ) async {
    final messenger = await _pumpMessenger(tester);

    showAppSnackBar(messenger, 'First message');
    showAppSnackBar(messenger, 'Second message', waitForCurrent: true);
    await tester.pumpAndSettle();
    expect(find.text('First message'), findsOneWidget);
    expect(find.text('Second message'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('First message'), findsNothing);
    expect(find.text('Second message'), findsOneWidget);
  });

  testWidgets('a waiting message follows one with an action after a while', (
    tester,
  ) async {
    final messenger = await _pumpMessenger(tester);

    showAppSnackBar(
      messenger,
      'Chat deleted',
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    );
    showAppSnackBar(messenger, 'Documents merged', waitForCurrent: true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(appSnackBarActionTime);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(find.text('Documents merged'), findsOneWidget);
  });

  testWidgets('a new message replaces the current one, not those waiting', (
    tester,
  ) async {
    final messenger = await _pumpMessenger(tester);

    showAppSnackBar(messenger, 'Page edit failed', waitForCurrent: true);
    showAppSnackBar(messenger, 'Pages saved', waitForCurrent: true);
    showAppSnackBar(messenger, 'Copied');
    await tester.pumpAndSettle();
    expect(find.text('Page edit failed'), findsNothing);
    expect(find.text('Copied'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Copied'), findsNothing);
    expect(find.text('Pages saved'), findsOneWidget);
  });

  testWidgets('clearAppSnackBars also drops the messages waiting', (
    tester,
  ) async {
    final messenger = await _pumpMessenger(tester);

    showAppSnackBar(messenger, 'First message');
    showAppSnackBar(messenger, 'Second message', waitForCurrent: true);
    await tester.pumpAndSettle();
    clearAppSnackBars(messenger);
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    showAppSnackBar(messenger, 'Third message', waitForCurrent: true);
    await tester.pumpAndSettle();
    expect(find.text('Third message'), findsOneWidget);
  });

  test('every snackbar of the app is shown with showAppSnackBar', () {
    final direct = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('app_snack_bar.dart') &&
            RegExp(r'\.(show|clear)SnackBars?\(')
                .hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(direct, isEmpty);
  });
}
