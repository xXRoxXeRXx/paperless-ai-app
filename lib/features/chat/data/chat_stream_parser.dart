import 'dart:async';
import 'dart:convert';

import 'chat_event.dart';
import 'paperless_ai_chat_json.dart';

/// Turns the text of a server-sent event stream from the Instance into
/// [ChatEvent]s.
///
/// The Instance sends every event as one `data: <json>` line followed by a
/// blank line, and a `: ping` comment about every 15 seconds. The parser
///
/// * joins events that arrive split across network [chunks],
/// * skips comments, unknown fields, unknown event types and malformed
///   JSON,
/// * ends when [chunks] ends, whether or not a `done` event came (an event
///   that was complete apart from its closing blank line is still
///   delivered), and
/// * stops reading [chunks] as soon as its listener cancels, which closes
///   the connection.
Stream<ChatEvent> parseChatEvents(Stream<String> chunks) =>
    Stream.eventTransformed(chunks, _ChatEventSink.new);

/// Reads lines from the chunks and emits one [ChatEvent] per blank line.
class _ChatEventSink implements EventSink<String> {
  _ChatEventSink(this._out);

  final EventSink<ChatEvent> _out;
  var _pending = '';
  final _data = <String>[];

  @override
  void add(String chunk) {
    _pending += chunk;
    while (true) {
      final end = _pending.indexOf('\n');
      if (end < 0) return;
      var line = _pending.substring(0, end);
      _pending = _pending.substring(end + 1);
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      line.isEmpty ? _dispatch() : _readField(line);
    }
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _out.addError(error, stackTrace);

  @override
  void close() {
    if (_pending.isNotEmpty) _readField(_pending);
    _pending = '';
    _dispatch();
    _out.close();
  }

  void _readField(String line) {
    if (line.startsWith(':')) return; // A comment, such as the keep-alive.
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    if (field != 'data') return;
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    _data.add(value);
  }

  void _dispatch() {
    if (_data.isEmpty) return;
    final payload = _data.join('\n');
    _data.clear();
    final Object? json;
    try {
      json = jsonDecode(payload);
    } on FormatException {
      return;
    }
    final event = parsePaperlessAiChatEvent(json);
    if (event != null) _out.add(event);
  }
}
