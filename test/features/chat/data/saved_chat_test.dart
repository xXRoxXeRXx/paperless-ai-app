import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/chat_message.dart';
import 'package:paperless_ai/features/chat/data/saved_chat.dart';

/// A record as the app wrote it up to 0.16.0. Users have such files on
/// their devices: never change it to make a test pass.
const _record0160 =
    '{"id":"archive-1790000000000000","updatedAt":"2026-12-01T10:30:00.000Z",'
    '"messages":['
    '{"role":"user","text":"What did I pay for water?"},'
    '{"role":"assistant","text":"40 EUR [1].","state":"complete","sources":['
    '{"n":1,"documentId":8,"title":"Water bill",'
    '"correspondent":"City Water","documentType":"Invoice",'
    '"created":"2026-03-14T00:00:00.000","tags":["Utilities"],'
    '"snippet":"Water <mark>usage</mark>","score":0.8123,"page":3},'
    '{"n":2,"documentId":3,"title":"Lease","tags":[],"snippet":"",'
    '"score":0.0,"citedInText":false}]},'
    '{"role":"user","text":"And for power?"},'
    '{"role":"assistant","text":"You pai","state":"stopped"}]}';

void main() {
  test('a chat saved by 0.16.0 is read in full', () {
    final chat = SavedChat.decode(_record0160)!;

    expect(chat.key.id, 'archive-1790000000000000');
    expect(chat.key, isA<ArchiveChatKey>());
    expect(chat.updatedAt.toUtc(), DateTime.utc(2026, 12, 1, 10, 30));
    expect(chat.messages.map((m) => m.text), [
      'What did I pay for water?',
      '40 EUR [1].',
      'And for power?',
      'You pai',
    ]);
    expect(chat.messages[1].state, AnswerState.complete);
    expect(chat.messages[3].state, AnswerState.stopped);
    expect(chat.messages[1].sources, [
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
        page: 3,
      ),
      const ChatSource(
        number: 2,
        documentId: 3,
        title: 'Lease',
        citedInText: false,
      ),
    ]);
  });

  test('the record format is unchanged since 0.16.0', () {
    final chat = SavedChat.decode(_record0160)!;

    expect(jsonDecode(chat.encode()), jsonDecode(_record0160));
  });

  test('a damaged source is left out; the rest of the chat stays', () {
    final chat = SavedChat.decode(
      '{"id":"document-8","updatedAt":"2026-12-01T10:30:00.000Z","messages":['
      '{"role":"user","text":"Q"},'
      '{"role":"assistant","text":"A","state":"complete","sources":['
      '"nope",{"n":1},{"n":2,"documentId":4,"tags":[1,"T"],"page":0}]}]}',
    )!;

    expect(chat.key, const DocumentChatKey(8));
    expect(chat.messages.last.sources, const [
      ChatSource(number: 2, documentId: 4, title: '', tags: ['T']),
    ]);
  });

  test('an unreadable record is null', () {
    expect(SavedChat.decode('not json'), isNull);
    expect(SavedChat.decode('[]'), isNull);
    expect(SavedChat.decode('{"id":"other-1"}'), isNull);
  });
}
