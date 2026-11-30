import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/widgets/app_swipe_to_delete.dart';

Future<void> _pumpSwipeRow(
  WidgetTester tester, {
  required String title,
  required Future<bool> Function() onDelete,
  String actionLabel = 'Delete item',
  bool enabled = true,
  bool removeOnConfirm = false,
  ThemeData? theme,
}) async {
  var removed = false;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) {
            if (removed) return const SizedBox.shrink();
            return AppSwipeToDelete(
              dismissKey: ValueKey(title),
              actionLabel: actionLabel,
              enabled: enabled,
              onDelete: () async {
                final confirmed = await onDelete();
                if (confirmed && removeOnConfirm) {
                  setState(() => removed = true);
                }
                return confirmed;
              },
              child: ListTile(title: Text(title)),
            );
          },
        ),
      ),
    ),
  );
}

bool _hasCustomAction(WidgetTester tester, String label) {
  final node = tester.getSemantics(find.byType(AppSwipeToDelete));
  final actionId = CustomSemanticsAction.getIdentifier(
    CustomSemanticsAction(label: label),
  );
  return node.getSemanticsData().customSemanticsActionIds?.contains(actionId) ??
      false;
}

void _performCustomAction(WidgetTester tester, String label) {
  final node = tester.getSemantics(find.byType(AppSwipeToDelete));
  final actionId = CustomSemanticsAction.getIdentifier(
    CustomSemanticsAction(label: label),
  );
  tester.binding.performSemanticsAction(
    SemanticsActionEvent(
      type: SemanticsAction.customAction,
      viewId: tester.view.viewId,
      nodeId: node.id,
      arguments: actionId,
    ),
  );
}

void main() {
  testWidgets(
    'end-to-start swipe invokes onDelete and dismisses when confirmed',
    (tester) async {
      var deleteCalls = 0;

      await _pumpSwipeRow(
        tester,
        title: 'Invoice',
        removeOnConfirm: true,
        onDelete: () async {
          deleteCalls++;
          return true;
        },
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

    await _pumpSwipeRow(
      tester,
      title: 'Contract',
      onDelete: () async {
        deleteCalls++;
        return false;
      },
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

    await _pumpSwipeRow(
      tester,
      title: 'Archive question',
      actionLabel: 'Delete chat',
      onDelete: () async {
        deleteCalls++;
        return true;
      },
    );

    expect(_hasCustomAction(tester, 'Delete chat'), isTrue);

    _performCustomAction(tester, 'Delete chat');
    await tester.pumpAndSettle();

    expect(deleteCalls, 1);
    semantics.dispose();
  });

  testWidgets('omits Dismissible and semantics action when disabled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await _pumpSwipeRow(
      tester,
      title: 'Read-only',
      enabled: false,
      onDelete: () async => true,
    );

    expect(find.text('Read-only'), findsOneWidget);
    expect(find.byType(Dismissible), findsNothing);
    expect(_hasCustomAction(tester, 'Delete item'), isFalse);
    semantics.dispose();
  });

  testWidgets('reveals error-colored delete icon background during swipe', (
    tester,
  ) async {
    final theme = AppTheme.light();

    await _pumpSwipeRow(
      tester,
      title: 'Receipt',
      theme: theme,
      onDelete: () async => false,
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
