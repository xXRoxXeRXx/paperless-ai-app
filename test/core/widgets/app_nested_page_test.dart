import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/widgets/app_nested_page.dart';

import '../../support/predictive_back.dart';

/// A list with an opened item over it in a Navigator of its own, as in the
/// Documents tab; [shown] stands for the tab being on screen.
class _Nested extends StatefulWidget {
  const _Nested({this.shown = true});

  final bool shown;

  @override
  State<_Nested> createState() => _NestedState();
}

class _NestedState extends State<_Nested> {
  bool open = true;

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: widget.shown,
    child: Navigator(
      pages: [
        const MaterialPage<void>(child: Scaffold(body: Text('List'))),
        if (open)
          const AppNestedPage<void>(child: Scaffold(body: Text('Item'))),
      ],
      onDidRemovePage: (_) => setState(() => open = false),
    ),
  );
}

Future<void> _pump(WidgetTester tester, {bool shown = true}) async {
  await tester.pumpWidget(MaterialApp(home: _Nested(shown: shown)));
  await tester.pumpAndSettle();
}

final _item = find.text('Item');
final _list = find.text('List', skipOffstage: false);

void main() {
  testWidgets('predictive back previews the list behind the item and '
      'closes the item', (tester) async {
    await _pump(tester);

    await predictiveBack(
      tester,
      whileHeld: () async {
        expect(find.text('List'), findsOneWidget);
        expect(_item, findsOneWidget);
      },
    );

    expect(_item, findsNothing);
    expect(find.text('List'), findsOneWidget);
  });

  testWidgets('a cancelled predictive back keeps the item', (tester) async {
    await _pump(tester);

    await predictiveBack(tester, commit: false);

    expect(_item, findsOneWidget);
  });

  testWidgets('a dialog over the Navigator takes back, not the item under '
      'it', (tester) async {
    await _pump(tester);
    showDialog<void>(
      context: tester.element(_item),
      builder: (_) => const AlertDialog(content: Text('Dialog')),
    );
    await tester.pumpAndSettle();

    expect(await predictiveBack(tester), isFalse);

    expect(find.text('Dialog'), findsNothing);
    expect(_item, findsOneWidget);
  });

  testWidgets('a page over the Navigator takes back, not the item under '
      'it', (tester) async {
    await _pump(tester);
    Navigator.of(tester.element(_item), rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Over')),
      ),
    );
    await tester.pumpAndSettle();

    await predictiveBack(tester);

    expect(find.text('Over'), findsNothing);
    expect(_item, findsOneWidget);
  });

  testWidgets('a hidden Navigator leaves back to the rest of the app', (
    tester,
  ) async {
    await _pump(tester, shown: false);

    expect(await predictiveBack(tester), isTrue);

    expect(find.text('Item', skipOffstage: false), findsOneWidget);
    expect(_list, findsOneWidget);
  });
}
