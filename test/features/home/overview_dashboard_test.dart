import 'dart:convert';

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
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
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

  group('recent documents', () {
    testWidgets('shows the three most recently added Documents, and opens '
        'one in Document Detail', (tester) async {
      final instance = FakeInstance()
        ..documents = const [
          FakeDocument(1, title: 'Oldest', added: '2026-09-01T08:00:00Z'),
          FakeDocument(2, title: 'Newest', added: '2026-11-20T08:00:00Z'),
          FakeDocument(3, title: 'Middle', added: '2026-10-01T08:00:00Z'),
          FakeDocument(4, title: 'Newer', added: '2026-11-01T08:00:00Z'),
        ];
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(find.text('Recent documents'), 100);
      await tester.pumpAndSettle();
      final newest = find.text('Newest');
      await tester.scrollUntilVisible(find.text('Middle'), 100);
      await tester.pumpAndSettle();
      expect(newest, findsOneWidget);
      expect(find.text('Newer'), findsOneWidget);
      expect(find.text('Oldest'), findsNothing);

      await tester.ensureVisible(newest);
      await tester.pumpAndSettle();
      await tester.tap(newest);
      await tester.pumpAndSettle();

      expect(find.text('Details'), findsOneWidget);
      expect(
        instance.requests.where((r) => r.uri.path == '/api/documents/2'),
        isNotEmpty,
      );
    });

    testWidgets('pull to refresh brings in a newly added Document', (
      tester,
    ) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Old letter')];
      await _startConnected(tester, instance);
      instance.documents = const [
        FakeDocument(2, title: 'New letter', added: '2026-11-25T08:00:00Z'),
        FakeDocument(1, title: 'Old letter'),
      ];

      await tester.fling(
        find.text('You are connected'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('New letter'), 100);
      expect(find.text('New letter'), findsOneWidget);
    });

    testWidgets('that could not load can be tried again', (tester) async {
      final instance = FakeInstance()
        ..documents = const [FakeDocument(1, title: 'Gas bill')]
        // Fails listing Documents, but not the read probe of the
        // Capabilities, which asks for a single one.
        ..failRequest = (request) =>
            request.uri.path == '/api/documents' &&
                request.uri.queryParameters['limit'] != '1'
            ? 500
            : null;
      await _startConnected(tester, instance);

      final failed = find.text('Could not load the latest documents.');
      await tester.scrollUntilVisible(failed, 100);
      expect(find.text('Gas bill'), findsNothing);

      instance.failRequest = null;
      final tryAgain = find.text('Try again');
      await tester.ensureVisible(tryAgain);
      await tester.pumpAndSettle();
      await tester.tap(tryAgain);
      await tester.pumpAndSettle();

      expect(failed, findsNothing);
      expect(find.text('Gas bill'), findsOneWidget);
    });

    testWidgets('are left out for a key without read permission', (
      tester,
    ) async {
      final instance = FakeInstance();
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'chat'});
      await _startConnected(tester, instance);

      await tester.scrollUntilVisible(find.text('Recent chats'), 100);
      expect(find.text('Recent documents'), findsNothing);
    });
  });

  group('recent chats', () {
    testWidgets('shows the three latest chats, most recent first', (
      tester,
    ) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'First question', day: 1);
      _saveChat(history, 'archive-2', 'Second question', day: 2);
      _saveChat(history, 'document-42', 'Third question', day: 3);
      _saveChat(history, 'archive-4', 'Fourth question', day: 4);
      await _startConnected(tester, FakeInstance(), history: history);

      await tester.scrollUntilVisible(find.text('Second question'), 100);
      await tester.pumpAndSettle();
      expect(find.text('First question'), findsNothing);
      final fourth = tester.getTopLeft(find.text('Fourth question')).dy;
      final third = tester.getTopLeft(find.text('Third question')).dy;
      final second = tester.getTopLeft(find.text('Second question')).dy;
      expect(fourth < third && third < second, isTrue);
    });

    testWidgets('tapping a past Archive Chat resumes it in the Chat tab', (
      tester,
    ) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'archive-1', 'Water costs?', answer: '40 EUR.');
      await _startConnected(tester, FakeInstance(), history: history);

      await _tapRecent(tester, find.text('Water costs?'));

      expect(_selectedTab(tester), 2);
      expect(find.text('40 EUR.'), findsOneWidget);
    });

    testWidgets('tapping a past Document Chat resumes it', (tester) async {
      final history = FakeChatHistoryStore();
      _saveChat(history, 'document-42', 'Who sent it?', answer: 'ACME Corp.');
      // An image, so no PDF view keeps timers running below the chat.
      final instance = FakeInstance()
        ..documents = const [FakeDocument(42, mimeType: 'image/png')];
      await _startConnected(tester, instance, history: history);

      await _tapRecent(tester, find.text('Who sent it?'));

      expect(find.text('ACME Corp.'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      // Lets the file of the Document below finish loading.
      await tester.pump();
      await tester.pumpAndSettle();
    });

    testWidgets('says where chats will show while there are none', (
      tester,
    ) async {
      await _startConnected(tester, FakeInstance());

      await tester.scrollUntilVisible(
        find.text('Your chats will show up here.'),
        100,
      );
      expect(find.text('Your chats will show up here.'), findsOneWidget);
    });
  });

  testWidgets('German: quick actions and previews are translated', (
    tester,
  ) async {
    await _startConnected(tester, FakeInstance(), locale: const Locale('de'));

    expect(find.text('Schnellzugriff'), findsOneWidget);
    expect(find.text('Dokumente ansehen'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Letzte Chats'), 100);
    expect(find.text('Neueste Dokumente'), findsOneWidget);
    expect(find.text('Deine Chats erscheinen hier.'), findsOneWidget);
  });
}

int _selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

/// Stores a past chat with [question] (and [answer]) on the device, as if
/// it ended on November [day].
void _saveChat(
  FakeChatHistoryStore history,
  String id,
  String question, {
  String answer = 'An answer.',
  int day = 1,
}) => history.records[id] = jsonEncode({
  'id': id,
  'updatedAt': DateTime.utc(2026, 11, day).toIso8601String(),
  'messages': [
    {'role': 'user', 'text': question},
    {'role': 'assistant', 'text': answer, 'state': 'complete'},
  ],
});

/// Scrolls the Overview to the recent item [target] and taps it.
Future<void> _tapRecent(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 100);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}
