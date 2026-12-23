import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/features/documents/presentation/busy_action.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

void main() {
  late Completer<void> action;
  late StateSetter setHost;
  late bool shown;

  Future<void> start(WidgetTester tester) async {
    // Made here, not in setUp, so that it completes on the test's fake clock.
    action = Completer<void>();
    shown = true;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setHost = setState;
              return shown ? _Host(() => action.future) : const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(find.text('idle'), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(find.text('busy'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  }

  testWidgets('is busy while the action runs, then shows done', (tester) async {
    await start(tester);

    action.complete();
    await tester.pumpAndSettle();

    expect(find.text('idle'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('shows the reason when the action fails', (tester) async {
    await start(tester);

    action.completeError(StateError('broken'));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('idle'), findsOneWidget);
    expect(find.text('Failed: ${l10n.errorUnexpected}'), findsOneWidget);
  });

  testWidgets('shows the outcome after the widget is gone', (tester) async {
    await start(tester);
    setHost(() => shown = false);
    await tester.pump();

    action.complete();
    await tester.pumpAndSettle();

    expect(find.byType(_Host), findsNothing);
    expect(find.text('Done'), findsOneWidget);
  });
}

class _Host extends StatefulWidget {
  const _Host(this.action);

  final Future<void> Function() action;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with BusyAction {
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => runBusy(
      widget.action,
      done: 'Done',
      failed: (reason) => 'Failed: $reason',
    ),
    child: Text(busy ? 'busy' : 'idle'),
  );
}
