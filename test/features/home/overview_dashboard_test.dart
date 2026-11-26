import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/theme/app_tokens.dart';

import '../../support/fake_chat_history_store.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

/// Starts the app already connected to [instance], on the Overview.
Future<void> _startConnected(
  WidgetTester tester,
  FakeInstance instance, {
  FakeChatHistoryStore? history,
  Locale locale = const Locale('en'),
}) => pumpTestApp(
  tester,
  locale: locale,
  instance: instance,
  store: FakeCredentialStore(fakeInstanceCredentials),
  history: history,
);

void main() {
  group('hero', () {
    testWidgets('shows the Instance URL in Geist Mono, the version, the '
        'archive mode and the username', (tester) async {
      await _startConnected(tester, FakeInstance(version: '4.6.1'));

      final url = tester.widget<Text>(find.text('https://fake.instance'));
      expect(url.style?.fontFamily, AppTypeTokens.monospaceFamily);
      expect(find.text('v4.6.1'), findsOneWidget);
      expect(find.text('Built-in Archive'), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
    });

    testWidgets('shows Companion Mode, and no username for a legacy key', (
      tester,
    ) async {
      final instance = FakeInstance()..archiveMode = FakeArchiveMode.paperless;
      instance.keys[FakeInstance.validKey] = const FakeApiKey.legacy();
      await _startConnected(tester, instance);

      expect(find.text('Companion Mode'), findsOneWidget);
      expect(find.text('anna'), findsNothing);
    });
  });

  group('quick actions', () {
    testWidgets('browse Documents opens the Documents tab', (tester) async {
      await _startConnected(tester, FakeInstance());

      await tester.tap(find.text('Browse documents'));
      await tester.pumpAndSettle();

      expect(_selectedTab(tester), 1);
    });

    testWidgets('a key without read permission gets browsing explained and '
        'disabled', (tester) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(
        scopes: {'chat'},
      );
      await _startConnected(tester, instance);

      expect(
        find.text('Your API Key lacks the read permission.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Browse documents'));
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
    });
  });
}

int _selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
