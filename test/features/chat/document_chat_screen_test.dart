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

const _lease = FakeDocument(4, title: 'Lease', mimeType: 'image/png');
const _phone = FakeDocument(9, title: 'Phone contract', mimeType: 'image/png');

/// Starts connected to [instance] and opens the Document titled [title].
Future<void> _openDocument(
  WidgetTester tester,
  FakeInstance instance, {
  String title = 'Lease',
  Locale locale = const Locale('en'),
}) async {
  await pumpTestApp(
    tester,
    locale: locale,
    instance: instance,
    store: FakeCredentialStore(_credentials),
  );
  await tester.tap(
    find.text(locale.languageCode == 'de' ? 'Dokumente' : 'Documents'),
  );
  await tester.pumpAndSettle();
  await _openFromList(tester, title);
}

Future<void> _openFromList(WidgetTester tester, String title) async {
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

Future<void> _askAboutIt(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Ask about this document'));
  await tester.pumpAndSettle();
}

/// Types [question] and sends it, then lets the answer arrive as far as
/// the Instance has sent it. Never settles: an answer may still stream.
Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('"Ask about this document" opens a Document Chat that streams '
      'the answer and can be stopped', (tester) async {
    final stream = StreamController<String>();
    final instance = FakeInstance()
      ..documents = const [_lease]
      ..chatStream = stream;
    await _openDocument(tester, instance);

    await _askAboutIt(tester);
    expect(find.text('Document Chat'), findsOneWidget);
    expect(find.text('Lease'), findsOneWidget);
    expect(find.text('Ask this document'), findsOneWidget);

    await _ask(tester, 'Until when does it run?');
    stream.add(
      FakeSse.status(
        'The document is long – using the most relevant passages.',
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect(
      find.text('The document is long – using the most relevant passages.'),
      findsOneWidget,
    );
    stream.add(FakeSse.delta('It runs until'));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('It runs until', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Stop answer'));
    await tester.pumpAndSettle();

    expect(instance.chatCancellations, 1);
    expect(find.text('Stopped'), findsOneWidget);
    expect(
      instance.requests.where((r) => r.uri.path == '/api/chat/document/4'),
      hasLength(1),
    );
  });

  testWidgets('each Document keeps its conversation when the user comes back', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = const [_lease, _phone];
    await _openDocument(tester, instance);
    await _askAboutIt(tester);
    instance.documentChatChunks = [
      FakeSse.delta('Until 2027.'),
      FakeSse.done(),
    ];
    await _ask(tester, 'Until when?');
    await tester.pumpAndSettle();

    // Back to the list, into another Document: its chat is empty.
    await _back(tester);
    await _back(tester);
    await _openFromList(tester, 'Phone contract');
    await _askAboutIt(tester);
    expect(find.text('Until when?'), findsNothing);

    // Back to the first Document: its conversation is still there.
    await _back(tester);
    await _back(tester);
    await _openFromList(tester, 'Lease');
    await _askAboutIt(tester);
    expect(find.text('Until when?'), findsOneWidget);
    expect(find.text('Until 2027.', findRichText: true), findsOneWidget);
  });

  testWidgets('an error while answering can be regenerated', (tester) async {
    final instance = FakeInstance()
      ..documents = const [_lease]
      ..aiConfigured = false;
    await _openDocument(tester, instance);
    await _askAboutIt(tester);

    await _ask(tester, 'Until when?');
    await tester.pumpAndSettle();

    expect(
      find.text('The Instance could not answer: No AI provider is configured'),
      findsOneWidget,
    );

    instance.aiConfigured = true;
    await tester.tap(find.byTooltip('Regenerate answer'));
    await tester.pumpAndSettle();
    expect(
      find.text('The Document does not say.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('a Document that is gone says it is not available', (
    tester,
  ) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openDocument(tester, instance);
    await _askAboutIt(tester);
    instance.documents = const [];

    await _ask(tester, 'Until when?');
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This document is not available. It may have been deleted, or your '
        'API Key can no longer read it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a rate limit shows the retry delay', (tester) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openDocument(tester, instance);
    await _askAboutIt(tester);
    instance.keys[FakeInstance.validKey] = instance.keys[FakeInstance.validKey]!
        .copyWith(rateLimited: true);

    await _ask(tester, 'q');
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Too many requests with this API Key. Try again in 12 seconds.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('works while chat across the archive is switched off', (
    tester,
  ) async {
    final instance = FakeInstance(ragEnabled: false)
      ..documents = const [_lease];
    await _openDocument(tester, instance);
    await _askAboutIt(tester);

    await _ask(tester, 'Until when?');
    await tester.pumpAndSettle();

    expect(
      find.text('The Document does not say.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('a key without the chat permission is not offered the action', (
    tester,
  ) async {
    final instance = FakeInstance()
      ..documents = const [_lease]
      ..keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});
    await _openDocument(tester, instance);

    expect(find.byTooltip('Ask about this document'), findsNothing);
  });

  testWidgets('works in German', (tester) async {
    final instance = FakeInstance()..documents = const [_lease];
    await _openDocument(tester, instance, locale: const Locale('de'));

    await tester.tap(find.byTooltip('Zu diesem Dokument fragen'));
    await tester.pumpAndSettle();

    expect(find.text('Frag dieses Dokument'), findsOneWidget);
  });
}
