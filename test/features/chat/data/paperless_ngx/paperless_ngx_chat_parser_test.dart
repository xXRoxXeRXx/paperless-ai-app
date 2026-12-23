import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/data/paperless_ngx/paperless_ngx_chat_parser.dart';

const _metadata =
    '\n\n__PAPERLESS_CHAT_METADATA__'
    '{"references":[{"id":8,"title":"Water bill"},{"id":3,"title":"Lease"}]}';

const _sources = ChatSources([
  ChatSource(number: 1, documentId: 8, title: 'Water bill', citedInText: false),
  ChatSource(number: 2, documentId: 3, title: 'Lease', citedInText: false),
]);

Future<List<ChatEvent>> _parse(List<String> chunks) =>
    parsePaperlessNgxChat(Stream.fromIterable(chunks)).toList();

String _text(List<ChatEvent> events) =>
    events.whereType<ChatDelta>().map((d) => d.text).join();

void main() {
  test('text, then the references as Sources, then done', () async {
    expect(await _parse(['You paid ', '**40 EUR**.$_metadata']), [
      const ChatDelta('You paid '),
      const ChatDelta('**40 EUR**.'),
      _sources,
      const ChatDone(),
    ]);
  });

  test(
    'the metadata may be split anywhere, never showing in the text',
    () async {
      const answer = 'Paid.$_metadata';
      for (var cut = 0; cut <= answer.length; cut++) {
        final events = await _parse([
          answer.substring(0, cut),
          answer.substring(cut),
        ]);
        expect(_text(events), 'Paid.', reason: 'cut at $cut');
        expect(events.sublist(events.length - 2), [_sources, const ChatDone()]);
      }
      final single = await _parse(answer.split(''));
      expect(_text(single), 'Paid.');
      expect(single, contains(_sources));
    },
  );

  test('without metadata the answer is complete without Sources', () async {
    expect(await _parse(['Hello', ' you']), [
      const ChatDelta('Hello'),
      const ChatDelta(' you'),
      const ChatDone(),
    ]);
  });

  test('text that only looks like a marker arrives in full', () async {
    const answer = 'One\n\n__PAPERLESS__ two.\n\nSorry, something else\n\n';
    final events = await _parse(answer.split(''));
    expect(_text(events), answer);
    expect(events.last, const ChatDone());
  });

  test('text is passed on at once, not kept until the end', () async {
    final chunks = StreamController<String>();
    final events = <ChatEvent>[];
    parsePaperlessNgxChat(chunks.stream).listen(events.add);
    chunks.add('First paragraph.\n\n');
    await pumpEventQueue();
    expect(events, [const ChatDelta('First paragraph.')]);
    chunks.add('Second.');
    await pumpEventQueue();
    expect(events.last, const ChatDelta('\n\nSecond.'));
    await chunks.close();
  });

  for (final (message, reason) in [
    (paperlessNgxChatFailed, ChatErrorReason.generating),
    (paperlessNgxChatNoContent, ChatErrorReason.noContent),
  ]) {
    test('"$message" is an error, also in pieces', () async {
      final error = ChatStreamError(message, reason: reason);
      expect(await _parse([message]), [error]);
      expect(await _parse(message.split('')), [error]);
    });
  }

  test('a failure in mid-answer keeps the text so far', () async {
    expect(await _parse(['You paid', paperlessNgxChatFailed]), [
      const ChatDelta('You paid'),
      const ChatStreamError(
        paperlessNgxChatFailed,
        reason: ChatErrorReason.generating,
      ),
    ]);
  });

  test('malformed references are left out', () async {
    const delimiter = '\n\n__PAPERLESS_CHAT_METADATA__';
    for (final json in ['', '{"refer', '[]', '{"references":[{"id":"8"},7]}']) {
      expect(await _parse(['Hi$delimiter$json']), [
        const ChatDelta('Hi'),
        const ChatDone(),
      ]);
    }
  });

  test('an empty answer is not done', () async {
    expect(await _parse([]), isEmpty);
  });

  test('a broken connection passes on the text held back', () async {
    final chunks = StreamController<String>();
    final events = <ChatEvent>[];
    final errors = <Object>[];
    parsePaperlessNgxChat(chunks.stream)
        .listen(events.add, onError: errors.add);
    chunks
      ..add('Hi. Sorry')
      ..addError(const UnreachableError());
    await chunks.close();
    await pumpEventQueue();
    expect(_text(events), 'Hi. Sorry');
    expect(errors.single, isA<UnreachableError>());
  });

  test('cancelling stops reading', () async {
    var cancelled = false;
    final chunks = StreamController<String>(onCancel: () => cancelled = true);
    final subscription = parsePaperlessNgxChat(chunks.stream).listen(null);
    chunks.add('Hi');
    await pumpEventQueue();
    await subscription.cancel();
    expect(cancelled, isTrue);
  });
}
