import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/chat_stream_parser.dart';

Future<List<ChatEvent>> _parse(List<String> chunks) =>
    parseChatEvents(Stream.fromIterable(chunks)).toList();

void main() {
  test('a delta event becomes a piece of answer text', () async {
    final events = await _parse(['data: {"type":"delta","text":"Hello"}\n\n']);

    expect(events, [const ChatDelta('Hello')]);
  });

  test('a whole answer arrives as status, sources, deltas and done', () async {
    final events = await _parse([
      'data: {"type":"status","message":"Searching documents…"}\n\n'
          'data: {"type":"sources","sources":[{"n":1,"documentId":8,'
          '"title":"Water bill","correspondent":"City Water",'
          '"documentType":"Invoice","created":"2026-03-14",'
          '"tags":["Utilities"],"snippet":"Water <mark>usage</mark>",'
          '"score":0.8123,"url":"https://x/documents/8"}]}\n\n',
      'data: {"type":"delta","text":"You paid 40 EUR [1]."}\n\n'
          'data: {"type":"done","usage":{"totalTokens":88},"model":"m"}\n\n',
    ]);

    expect(events, [
      const ChatStatus('Searching documents…', step: ChatStep.searching),
      ChatSources([
        ChatSource(
          number: 1,
          documentId: 8,
          title: 'Water bill',
          correspondent: 'City Water',
          documentType: 'Invoice',
          created: DateTime(2026, 3, 14),
          tags: const ['Utilities'],
          snippet: 'Water <mark>usage</mark>',
          score: 0.8123,
        ),
      ]),
      const ChatDelta('You paid 40 EUR [1].'),
      const ChatDone(),
    ]);
  });

  test('an event split across chunks is joined', () async {
    final events = await _parse([
      'da',
      'ta: {"type":"delta",',
      '"text":"Hel',
      'lo"}\n',
      '\ndata: {"type":"delta","text":" world"}\n\n',
    ]);

    expect(events, [const ChatDelta('Hello'), const ChatDelta(' world')]);
  });

  test('keep-alive comments are ignored', () async {
    final events = await _parse([
      ': ping\n\n',
      'data: {"type":"delta","text":"A"}\n\n: ping\n\n',
      ': ping\n\n',
    ]);

    expect(events, [const ChatDelta('A')]);
  });

  test('CRLF line endings are understood', () async {
    final events = await _parse(['data: {"type":"delta","text":"A"}\r\n\r\n']);

    expect(events, [const ChatDelta('A')]);
  });

  test('a stream that ends without done simply ends', () async {
    final events = await _parse([
      'data: {"type":"delta","text":"Half an ans"}\n\n',
    ]);

    expect(events, [const ChatDelta('Half an ans')]);
  });

  test('a last event without its closing blank line is still read', () async {
    final events = await _parse(['data: {"type":"done"}']);

    expect(events, [const ChatDone()]);
  });

  test('an event cut off mid-JSON at the end is dropped', () async {
    final events = await _parse([
      'data: {"type":"delta","text":"A"}\n\n',
      'data: {"type":"delta","te',
    ]);

    expect(events, [const ChatDelta('A')]);
  });

  test('an error event carries the Instance message', () async {
    final events = await _parse([
      'data: {"type":"error","message":"Invalid API key"}\n\n',
    ]);

    expect(events, [const ChatStreamError('Invalid API key')]);
  });

  test('known status texts are recognised, others kept as received', () {
    for (final (message, step) in [
      ('Understanding the question…', ChatStep.understanding),
      ('Understanding the question...', ChatStep.understanding),
      (' Searching documents... ', ChatStep.searching),
      ('Writing answer…', ChatStep.writing),
      (
        'The search index is still empty – indexing has started, please try '
            'again in a moment.',
        ChatStep.indexEmpty,
      ),
      (
        'The document is long – using the most relevant passages.',
        ChatStep.documentLong,
      ),
      (' Reading the stars… ', null),
    ]) {
      expect(
        ChatEvent.tryParse({'type': 'status', 'message': message}),
        ChatStatus(message, step: step),
      );
    }
  });

  test('unknown events and malformed JSON are skipped', () async {
    final events = await _parse([
      'data: {"type":"thinking","text":"x"}\n\n',
      'data: not json\n\n',
      'event: other\nid: 3\ndata: {"type":"delta","text":"B"}\n\n',
    ]);

    expect(events, [const ChatDelta('B')]);
  });

  test('sources without marker or document id are left out', () async {
    final events = await _parse([
      'data: {"type":"sources","sources":[{"documentId":1},{"n":2},'
          '{"n":3,"documentId":4}]}\n\n',
    ]);

    expect(events, [
      const ChatSources([ChatSource(number: 3, documentId: 4, title: '')]),
    ]);
  });

  test('cancelling stops reading the network stream', () async {
    var cancelled = false;
    final network = StreamController<String>(onCancel: () => cancelled = true);
    final received = <ChatEvent>[];
    final subscription = parseChatEvents(network.stream).listen(received.add);

    network.add('data: {"type":"delta","text":"A"}\n\n');
    await pumpEventQueue();
    await subscription.cancel();

    expect(received, [const ChatDelta('A')]);
    expect(cancelled, isTrue);
  });

  test('parses optional positive page number from source payload and '
      'preserves it through toJson', () async {
    final events = await _parse([
      'data: {"type":"sources","sources":['
          '{"n":1,"documentId":10,"title":"A","page":3},'
          '{"n":2,"documentId":11,"title":"B","pageNumber":5},'
          '{"n":3,"documentId":12,"title":"C","page_number":7},'
          '{"n":4,"documentId":13,"title":"D","page":0},'
          '{"n":5,"documentId":14,"title":"E","page":-2}'
          ']}\n\n',
    ]);

    final sources = (events.single as ChatSources).sources;
    expect(sources.map((s) => s.page), [3, 5, 7, null, null]);
    expect(ChatSource.tryParse(sources.first.toJson()), sources.first);
    expect(sources[3].toJson().containsKey('page'), isFalse);
  });
}
