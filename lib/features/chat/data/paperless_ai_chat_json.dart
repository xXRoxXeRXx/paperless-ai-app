import '../../../core/clock/day_range.dart';
import 'chat_event.dart';
import 'chat_filters.dart';
import 'chat_repository.dart';

// How the Paperless-AI API writes chats, and how the app's chat models map
// onto it. Only the Paperless-AI chat repository and its stream parser use
// this; the models know nothing of the wire format, and chats saved on the
// device have a format of their own (`SavedChat`).

/// The event for one decoded JSON object of an answer stream; null for
/// unknown or malformed events, which the app skips.
ChatEvent? parsePaperlessAiChatEvent(Object? json) {
  if (json is! Map) return null;
  return switch (json['type']) {
    'delta' => switch (json['text']) {
      final String text => ChatDelta(text),
      _ => null,
    },
    'status' => switch (json['message']) {
      final String message => ChatStatus(message, step: _step(message)),
      _ => null,
    },
    'sources' => ChatSources([
      if (json['sources'] case final List sources)
        for (final source in sources) ?_source(source),
    ]),
    'done' => const ChatDone(),
    'error' => ChatStreamError(
      json['message'] is String ? json['message'] as String : '',
    ),
    _ => null,
  };
}

/// What the English status text [message] says; null when the app does not
/// know it.
ChatStep? _step(String message) => switch (message.trim()) {
  'Understanding the question…' ||
  'Understanding the question...' => ChatStep.understanding,
  'Searching documents…' || 'Searching documents...' => ChatStep.searching,
  'Writing answer…' || 'Writing answer...' => ChatStep.writing,
  'The search index is still empty – indexing has started, please try again in a moment.' =>
    ChatStep.indexEmpty,
  'The document is long – using the most relevant passages.' =>
    ChatStep.documentLong,
  _ => null,
};

/// One source (a `RagSource`); null when [json] lacks a marker or Document
/// id.
ChatSource? _source(Object? json) {
  if (json is! Map) return null;
  final number = json['n'];
  final id = json['documentId'];
  if (number is! int || id is! int) return null;
  String? text(String key) => json[key] is String ? json[key] as String : null;
  final created = text('created');
  final tags = json['tags'];
  final score = json['score'];
  final page = json['page'] ?? json['pageNumber'] ?? json['page_number'];
  return ChatSource(
    number: number,
    documentId: id,
    title: text('title') ?? '',
    correspondent: text('correspondent'),
    documentType: text('documentType'),
    created: created == null ? null : DateTime.tryParse(created),
    tags: [
      if (tags is List)
        for (final tag in tags)
          if (tag is String) tag,
    ],
    snippet: text('snippet') ?? '',
    score: score is num ? score.toDouble() : 0,
    page: page is int && page > 0 ? page : null,
  );
}

/// One entry of the `history` sent with a question.
Map<String, Object?> paperlessAiChatTurn(ChatTurn turn) => {
  'role': switch (turn.role) {
    ChatRole.user => 'user',
    ChatRole.assistant => 'assistant',
  },
  'content': turn.content,
};

/// The `filters` object of `POST /api/rag/chat`, with only the set filters.
Map<String, Object?> paperlessAiChatFilters(ChatFilters filters) => {
  if (filters.created.from case final from?) 'from': DayRange.format(from),
  if (filters.created.to case final to?) 'to': DayRange.format(to),
  'correspondent': ?filters.correspondent,
  'documentType': ?filters.documentType,
};

/// The answer of `GET /api/rag/filters`, skipping anything that is not a
/// name.
ChatFilterOptions parsePaperlessAiChatFilterOptions(Object? json) {
  if (json is! Map) return const ChatFilterOptions();
  List<String> names(Object? list) => [
    if (list is List)
      for (final name in list)
        if (name is String && name.isNotEmpty) name,
  ];
  return ChatFilterOptions(
    correspondents: names(json['correspondents']),
    documentTypes: names(json['documentTypes']),
  );
}
