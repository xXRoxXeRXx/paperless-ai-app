import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_swipe_to_delete.dart';

void main() {
  testWidgets(
    'end-to-start swipe invokes onDelete and dismisses when confirmed',
    (tester) async {
      var deleteCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                if (deleteCalls > 0) return const SizedBox.shrink();
                return AppSwipeToDelete(
                  dismissKey: const ValueKey('item-1'),
                  actionLabel: 'Delete item',
                  onDelete: () async {
                    setState(() => deleteCalls++);
                    return true;
                  },
                  child: const ListTile(title: Text('Invoice')),
                );
              },
            ),
          ),
        ),
      );

      await tester.drag(find.text('Invoice'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect(deleteCalls, 1);
      expect(find.text('Invoice'), findsNothing);
    },
  );

  testWidgets('keeps child in tree when onDelete returns false', (
    tester,
  ) async {
    var deleteCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppSwipeToDelete(
            dismissKey: const ValueKey('item-2'),
            actionLabel: 'Delete item',
            onDelete: () async {
              deleteCalls++;
              return false;
            },
            child: const ListTile(title: Text('Contract')),
          ),
        ),
      ),
    );

    await tester.drag(find.text('Contract'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(deleteCalls, 1);
    expect(find.text('Contract'), findsOneWidget);
  });

  testWidgets('exposes custom semantics action that invokes onDelete', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var deleteCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppSwipeToDelete(
            dismissKey: const ValueKey('item-3'),
            actionLabel: 'Delete chat',
            onDelete: () async {
              deleteCalls++;
              return true;
            },
            child: const ListTile(title: Text('Archive question')),
          ),
        ),
      ),
    );

    final node = tester.getSemantics(find.byType(AppSwipeToDelete));
    final actionId = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: 'Delete chat'),
    );
    expect(
      node.getSemanticsData().customSemanticsActionIds,
      contains(actionId),
    );

    tester
        .renderObject(find.byType(AppSwipeToDelete))
        .owner!
        .semanticsOwner!
        .performAction(node.id, SemanticsAction.customAction, actionId);
    await tester.pumpAndSettle();

    expect(deleteCalls, 1);
    semantics.dispose();
  });

  testWidgets('omits Dismissible and semantics action when disabled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: AppSwipeToDelete(
            dismissKey: const ValueKey('item-4'),
            actionLabel: 'Delete item',
            enabled: false,
            onDelete: () async => true,
            child: const ListTile(title: Text('Read-only')),
          ),
        ),
      ),
    );

    expect(find.text('Read-only'), findsOneWidget);
    expect(find.byType(Dismissible), findsNothing);
    final node = tester.getSemantics(find.byType(AppSwipeToDelete));
    final actionId = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: 'Delete item'),
    );
    expect(
      node.getSemanticsData().customSemanticsActionIds,
      isNot(contains(actionId)),
    );
    semantics.dispose();
  });

  testWidgets('reveals error-colored delete icon background during swipe', (
    tester,
  ) async {
    final theme = AppTheme.light();

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: AppSwipeToDelete(
            dismissKey: const ValueKey('item-5'),
            actionLabel: 'Delete item',
            onDelete: () async => false,
            child: const ListTile(title: Text('Receipt')),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Receipt')),
    );
    await gesture.moveBy(const Offset(-120, 0));
    await tester.pump();

    final background = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(Dismissible),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(background.color, theme.colorScheme.error);

    final icon = tester.widget<Icon>(find.byIcon(Icons.delete_outline));
    expect(icon.color, theme.colorScheme.onError);

    await gesture.up();
    await tester.pumpAndSettle();
  });
}
