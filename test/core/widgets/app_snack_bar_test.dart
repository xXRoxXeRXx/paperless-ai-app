import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_snack_bar.dart';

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
}
