import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/capabilities/capabilities_gate.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/widgets/app_loading_indicator.dart';
import 'package:paperless_ai/core/widgets/app_state_view.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

class _FakeCapabilities extends CapabilitiesController {
  _FakeCapabilities(this.detect);

  final Future<Capabilities?> Function() detect;

  @override
  Future<Capabilities?> build() => detect();
}

Capabilities _capabilities({
  bool canRead = true,
  Access calendar = Access.available,
  Access trash = Access.available,
}) => Capabilities(
  archiveMode: ArchiveMode.builtIn,
  instanceVersion: '4.11.0',
  canRead: canRead,
  canWrite: true,
  archiveChat: Access.available,
  documentChat: Access.available,
  upload: Access.available,
  calendar: calendar,
  trash: trash,
  hasLibraries: false,
);

void main() {
  final l10n = AppLocalizationsEn();

  Future<void> pumpGate(
    WidgetTester tester,
    GatedFunction function,
    Future<Capabilities?> Function() detect,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          capabilitiesProvider.overrideWith(() => _FakeCapabilities(detect)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CapabilitiesGate(
              function: function,
              builder: (_, _, _) => const Text('content'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows progress while detecting, then the content', (
    tester,
  ) async {
    final detected = Completer<Capabilities?>();
    await pumpGate(tester, GatedFunction.trash, () => detected.future);

    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(find.text('content'), findsNothing);

    detected.complete(_capabilities());
    await tester.pumpAndSettle();

    expect(find.text('content'), findsOneWidget);
    expect(find.byType(AppStateView), findsNothing);
  });

  testWidgets('offers to check again after detection failed', (tester) async {
    var fails = true;
    await pumpGate(tester, GatedFunction.metadata, () async {
      if (fails) throw Exception('offline');
      return _capabilities();
    });
    await tester.pumpAndSettle();

    expect(find.text(l10n.capabilitiesCheckFailed), findsOneWidget);
    expect(find.text('content'), findsNothing);

    fails = false;
    await tester.tap(find.text(l10n.capabilitiesCheckAgain));
    await tester.pumpAndSettle();

    expect(find.text('content'), findsOneWidget);
  });

  // What each screen says when its function is not available; only the
  // Calendar has the badge.
  for (final (function, capabilities, title, message, icon, hasBadge) in [
    (
      GatedFunction.calendar,
      _capabilities(calendar: Access.missingPermission),
      l10n.calendarTitle,
      l10n.accessCalendarMissingPermission,
      Icons.calendar_month_outlined,
      true,
    ),
    (
      GatedFunction.calendar,
      _capabilities(calendar: Access.disabledOnInstance),
      l10n.calendarTitle,
      l10n.accessCalendarDisabled,
      Icons.calendar_month_outlined,
      true,
    ),
    (
      GatedFunction.trash,
      _capabilities(trash: Access.missingPermission),
      l10n.trashTitle,
      l10n.trashMissingPermission,
      Icons.delete_outline,
      false,
    ),
    (
      GatedFunction.trash,
      _capabilities(trash: Access.disabledOnInstance),
      l10n.trashTitle,
      l10n.trashUnavailable,
      Icons.delete_outline,
      false,
    ),
    (
      GatedFunction.metadata,
      _capabilities(canRead: false),
      l10n.metadataTitle,
      l10n.metadataMissingPermission,
      Icons.label_outline,
      false,
    ),
    (
      GatedFunction.shareLinksOverview,
      _capabilities(),
      l10n.shareLinks,
      l10n.shareLinksOverviewUnavailable,
      Icons.link_off,
      false,
    ),
  ]) {
    testWidgets('${function.name} not available: $message', (tester) async {
      await pumpGate(tester, function, () async => capabilities);
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.byIcon(icon), findsOneWidget);
      expect(
        find.text(l10n.chatUnavailableBadge),
        hasBadge ? findsOneWidget : findsNothing,
      );
      expect(find.text('content'), findsNothing);
    });
  }
}
