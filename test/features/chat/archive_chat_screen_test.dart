import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_app.dart';

final _credentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

Future<void> _openChat(
  WidgetTester tester,
  FakeInstance instance, {
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Archiv-Chat' : 'Archive Chat'),
  );
  await tester.pumpAndSettle();
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await _arrive(tester);
}

Future<void> _arrive(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Lets the end of a response stream arrive. dio delivers it outside the
/// fake test clock, so it needs a moment of real time.
Future<void> _letStreamClose(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

const _waterBill = FakeSemanticSource(
  8,
  title: 'Water bill',
  score: 0.81,
  correspondent: 'City Water',
  created: '2026-03-14',
  snippet: 'Annual water <mark>consumption</mark> 40 EUR',
);

void main() {
  testWidgets('the answer streams in, with a progress line until text starts', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);

    await _ask(tester, 'What did I pay for water?');
    expect(find.text('What did I pay for water?'), findsOneWidget);

    stream.add(FakeSse.status('Searching documents…'));
    await _arrive(tester);
    expect(find.text('Searching documents…'), findsOneWidget);

    stream.add(FakeSse.delta('You paid '));
    await _arrive(tester);
    expect(find.text('Searching documents…'), findsNothing);
    expect(find.text('You paid', findRichText: true), findsOneWidget);

    stream.add(FakeSse.delta('40 EUR.'));
    await _arrive(tester);
    expect(find.text('You paid 40 EUR.', findRichText: true), findsOneWidget);

    stream
      ..add(FakeSse.done())
      ..close();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Stop answer'), findsNothing);
    expect(find.byTooltip('Send'), findsOneWidget);
  });

  testWidgets('the stop button ends the answer and keeps its text', (
    tester,
  ) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()..chatStream = stream;
    await _openChat(tester, instance);
    await _ask(tester, 'Tell me everything');
    stream.add(FakeSse.delta('Once upon'));
    await _arrive(tester);

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    expect(instance.chatCancellations, 1);
    expect(find.text('Once upon', findRichText: true), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.byTooltip('Send'), findsOneWidget);
  });

  testWidgets('Sources are listed under the answer and markers name them', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..chatChunks = [
        FakeSse.status('Searching documents…'),
        FakeSse.sources(const [_waterBill]),
        FakeSse.delta('You paid 40 EUR [1]. See also [7].'),
        FakeSse.done(),
      ];
    await _openChat(tester, instance);

    await _ask(tester, 'What did I pay for water?');
    await tester.pumpAndSettle();

    expect(find.text('Sources'), findsOneWidget);
    expect(find.text('Water bill'), findsOneWidget);
    expect(find.text('Mar 14, 2026 · City Water'), findsOneWidget);
    expect(
      find.text('Annual water consumption 40 EUR', findRichText: true),
      findsOneWidget,
    );
    // Marker 1 is linked to its Source; 7 is no Source and stays text.
    expect(find.byTooltip('Source 1: Water bill'), findsOneWidget);
    expect(find.byTooltip(RegExp('Source 7')), findsNothing);
    expect(
      find.textContaining('See also [7].', findRichText: true),
      findsOneWidget,
    );
  });

  group('errors show in the conversation with a Regenerate action', () {
    testWidgets('chat switched off on the Instance', (tester) async {
      final instance = FakeInstance();
      await _openChat(tester, instance);
      instance.ragEnabled = false;

      await _ask(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text('Chat is switched off on your Paperless-AI Instance.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Regenerate answer'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      // No text to copy or share.
      expect(find.byTooltip('Copy answer'), findsNothing);
      expect(find.byTooltip('Share answer'), findsNothing);
    });

    testWidgets('no AI provider configured', (tester) async {
      final instance = FakeInstance()..aiConfigured = false;
      await _openChat(tester, instance);

      await _ask(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No AI provider is set up on your Paperless-AI Instance. '
          'An administrator needs to configure one.',
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Regenerate answer'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('rate limited', (tester) async {
      final instance = FakeInstance();
      await _openChat(tester, instance);
      instance.keys[FakeInstance.validKey] = instance
          .keys[FakeInstance.validKey]!
          .copyWith(rateLimited: true);

      await _ask(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Too many requests with this API Key. Try again in 12 seconds.',
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Regenerate answer'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('an error while answering', (tester) async {
      final instance = FakeInstance()
        ..chatChunks = [FakeSse.error('Invalid API key for the provider')];
      await _openChat(tester, instance);

      await _ask(tester, 'q');
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The Instance could not answer: Invalid API key for the provider',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an answer that is cut off', (tester) async {
      final instance = FakeInstance()..chatChunks = [FakeSse.delta('Half')];
      await _openChat(tester, instance);

      await _ask(tester, 'q');
      await _letStreamClose(tester);
      expect(find.text('Half', findRichText: true), findsOneWidget);
      expect(
        find.text('The answer was cut off before it was finished.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Copy answer'), findsOneWidget);
      expect(find.byTooltip('Regenerate answer'), findsOneWidget);
    });

    testWidgets('network failure, then regenerate', (tester) async {
      final instance = FakeInstance();
      await _openChat(tester, instance);
      instance.networkFailure = FakeNetworkFailure.unreachable;

      await _ask(tester, 'Where is my lease?');
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be reached'), findsOneWidget);

      instance.networkFailure = null;
      await tester.tap(find.byTooltip('Regenerate answer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('cannot be reached'), findsNothing);
      expect(find.text('Where is my lease?'), findsOneWidget);
      expect(
        find.text('No Document mentions that.', findRichText: true),
        findsOneWidget,
      );
    });
  });

  testWidgets('a key that loses the chat permission gets it explained', (
    tester,
  ) async {
    final instance = FakeInstance();
    await _openChat(tester, instance);
    instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});

    await _ask(tester, 'q');
    await tester.pumpAndSettle();

    expect(
      find.text('Your API Key lacks the chat permission.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the home entry is disabled with the reason when chat is off', (
    tester,
  ) async {
    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      instance: FakeInstance(ragEnabled: false),
      store: FakeCredentialStore(_credentials),
    );

    await tester.tap(find.text('Archive Chat'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Chat is switched off on this Instance.'), findsOneWidget);
  });

  testWidgets('works in German', (tester) async {
    final instance = FakeInstance()..aiConfigured = false;
    await _openChat(tester, instance, locale: const Locale('de'));

    expect(find.text('Frag dein Archiv'), findsOneWidget);
    await _ask(tester, 'Was habe ich bezahlt?');
    await tester.pumpAndSettle();

    expect(find.byTooltip('Antwort neu erzeugen'), findsOneWidget);
  });
}
