import 'dart:async';
import 'dart:convert';

import '../chat_event.dart';

/// What Paperless-ngx writes in place of (the rest of) an answer it failed
/// to generate.
const paperlessNgxChatFailed =
    'Sorry, something went wrong while generating a response.';

/// What Paperless-ngx answers when no Document has anything on the question,
/// also while its AI index is empty.
const paperlessNgxChatNoContent =
    "Sorry, I couldn't find any content to answer your question.";

/// Separates the answer from the JSON that names its references.
const _metadataDelimiter = '\n\n__PAPERLESS_CHAT_METADATA__';

/// Turns the streamed answer of Paperless-ngx into [ChatEvent]s: plain
/// Markdown text and, when it has references, [_metadataDelimiter] with
/// `{"references":[{"id":…,"title":…}]}` at the very end.
///
/// The parser
///
/// * passes the text on as it arrives, holding back only an end that may
///   be the start of the delimiter or of one of the two fixed messages,
///   which may be split across [chunks],
/// * reports those messages as a [ChatStreamError],
/// * ends an answer with [ChatDone]; malformed references are left out, and
///   without any text there is no [ChatDone], and
/// * stops reading [chunks] as soon as its listener cancels, which closes
///   the connection.
Stream<ChatEvent> parsePaperlessNgxChat(Stream<String> chunks) =>
    Stream.eventTransformed(chunks, _PaperlessNgxChatSink.new);

class _PaperlessNgxChatSink implements EventSink<String> {
  _PaperlessNgxChatSink(this._out);

  final EventSink<ChatEvent> _out;

  /// The text not passed on yet, or, from the delimiter on, the metadata.
  var _pending = '';
  var _inMetadata = false;
  var _hasText = false;

  @override
  void add(String chunk) {
    _pending += chunk;
    if (_inMetadata) return;
    final delimiter = _pending.indexOf(_metadataDelimiter);
    if (delimiter >= 0) {
      final metadata = _pending.substring(
        delimiter + _metadataDelimiter.length,
      );
      _emitText(delimiter);
      _pending = metadata;
      _inMetadata = true;
      return;
    }
    _emitText(_pending.length - _heldBack());
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    if (!_inMetadata) _emitText(_pending.length);
    _out.addError(error, stackTrace);
  }

  @override
  void close() {
    if (_inMetadata) {
      final sources = _sources(_pending);
      if (sources.isNotEmpty) _out.add(ChatSources(sources));
    } else if (_failureReason() case final reason?) {
      _out.add(ChatStreamError(_pending, reason: reason));
      _out.close();
      return;
    } else {
      _emitText(_pending.length);
    }
    if (_hasText) _out.add(const ChatDone());
    _out.close();
  }

  /// Which fixed message [_pending] is; null when it is answer text.
  ChatErrorReason? _failureReason() => switch (_pending) {
    paperlessNgxChatFailed => ChatErrorReason.generating,
    paperlessNgxChatNoContent when !_hasText => ChatErrorReason.noContent,
    _ => null,
  };

  /// Passes on the first [length] characters of [_pending].
  void _emitText(int length) {
    if (length > 0) {
      _out.add(ChatDelta(_pending.substring(0, length)));
      _hasText = true;
    }
    _pending = _pending.substring(length);
  }

  /// How long the end of [_pending] is that begins the delimiter or a
  /// fixed message (or is all of one).
  int _heldBack() {
    var held = 0;
    for (final marker in const [
      _metadataDelimiter,
      paperlessNgxChatFailed,
      paperlessNgxChatNoContent,
    ]) {
      var length = marker.length < _pending.length
          ? marker.length
          : _pending.length;
      while (length > held && !_pending.endsWith(marker.substring(0, length))) {
        length--;
      }
      if (length > held) held = length;
    }
    return held;
  }

  /// The Sources in [metadata], numbered in the order given. The answer
  /// text does not cite them by number.
  static List<ChatSource> _sources(String metadata) {
    final Object? json;
    try {
      json = jsonDecode(metadata);
    } on FormatException {
      return const [];
    }
    final references = json is Map ? json['references'] : null;
    var number = 0;
    return [
      if (references is List)
        for (final reference in references)
          if (reference case {'id': final int id})
            ChatSource(
              number: ++number,
              documentId: id,
              title: switch (reference['title']) {
                final String title => title,
                _ => '',
              },
              citedInText: false,
            ),
    ];
  }
}
