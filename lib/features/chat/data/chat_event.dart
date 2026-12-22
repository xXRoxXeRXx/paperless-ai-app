import 'package:flutter/foundation.dart';

import '../../../core/instance/instance_error.dart';

/// One Source of a chat answer: a Document the answer cites as evidence,
/// with the passage it was drawn from (a `RagSource`). Correspondent, type
/// and tags arrive as names, not ids. Paperless-ngx names only the Document.
@immutable
class ChatSource {
  const ChatSource({
    required this.number,
    required this.documentId,
    required this.title,
    this.correspondent,
    this.documentType,
    this.created,
    this.tags = const [],
    this.snippet = '',
    this.score = 0,
    this.page,
    this.citedInText = true,
  });

  /// The marker the answer cites this Source with, as `[number]`.
  final int number;
  final int documentId;
  final String title;
  final String? correspondent;
  final String? documentType;
  final DateTime? created;
  final List<String> tags;

  /// The passage the answer drew on. Plain text that may carry `<mark>`
  /// highlights; never rendered as HTML.
  final String snippet;

  /// Relevance; higher is more relevant.
  final double score;

  /// Optional 1-based PDF page number when provided by the Instance.
  final int? page;

  /// Whether the answer text cites this Source with its [number]. False on
  /// Paperless-ngx: a `[1]` in its text means something else.
  final bool citedInText;

  /// Whether there is more to show of it than its title.
  bool get hasPreview =>
      snippet.trim().isNotEmpty || correspondent != null || created != null;

  /// Parses one source; null when [json] lacks a marker or document id.
  static ChatSource? tryParse(Object? json) {
    if (json is! Map) return null;
    final number = json['n'];
    final id = json['documentId'];
    if (number is! int || id is! int) return null;
    String? text(String key) =>
        json[key] is String ? json[key] as String : null;
    final created = text('created');
    final tags = json['tags'];
    final score = json['score'];
    final rawPage = json['page'] ?? json['pageNumber'] ?? json['page_number'];
    final page = rawPage is int && rawPage > 0 ? rawPage : null;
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
      page: page,
      citedInText: json['citedInText'] != false,
    );
  }

  /// This source in the Instance's form, which [tryParse] reads back.
  Map<String, Object?> toJson() => {
    'n': number,
    'documentId': documentId,
    'title': title,
    'correspondent': ?correspondent,
    'documentType': ?documentType,
    'created': ?created?.toIso8601String(),
    'tags': tags,
    'snippet': snippet,
    'score': score,
    'page': ?page,
    if (!citedInText) 'citedInText': false,
  };

  @override
  bool operator ==(Object other) =>
      other is ChatSource &&
      other.number == number &&
      other.documentId == documentId &&
      other.title == title &&
      other.correspondent == correspondent &&
      other.documentType == documentType &&
      other.created == created &&
      listEquals(other.tags, tags) &&
      other.snippet == snippet &&
      other.score == score &&
      other.page == page &&
      other.citedInText == citedInText;

  @override
  int get hashCode => Object.hash(
    number,
    documentId,
    title,
    correspondent,
    documentType,
    created,
    Object.hashAll(tags),
    snippet,
    score,
    page,
    citedInText,
  );

  @override
  String toString() => 'ChatSource($number, document $documentId)';
}

/// One event of a chat answer stream, as the Instance sends it for Archive
/// Chat and Document Chat alike.
@immutable
sealed class ChatEvent {
  const ChatEvent();

  /// The event for one decoded JSON object; null for unknown or malformed
  /// events, which the app skips.
  static ChatEvent? tryParse(Object? json) {
    if (json is! Map) return null;
    return switch (json['type']) {
      'delta' => switch (json['text']) {
        final String text => ChatDelta(text),
        _ => null,
      },
      'status' => switch (json['message']) {
        final String message => ChatStatus(message),
        _ => null,
      },
      'sources' => ChatSources([
        if (json['sources'] case final List sources)
          for (final source in sources) ?ChatSource.tryParse(source),
      ]),
      'done' => const ChatDone(),
      'error' => ChatStreamError(
        json['message'] is String ? json['message'] as String : '',
      ),
      _ => null,
    };
  }
}

/// The next piece of the answer text.
final class ChatDelta extends ChatEvent {
  const ChatDelta(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is ChatDelta && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'ChatDelta($text)';
}

/// What the Instance is doing right now, such as searching. Transient: it
/// is replaced by the next status or by the answer text.
final class ChatStatus extends ChatEvent {
  const ChatStatus(this.message);

  /// An English text from the Instance, shown as it is.
  final String message;

  @override
  bool operator ==(Object other) =>
      other is ChatStatus && other.message == message;

  @override
  int get hashCode => message.hashCode;

  @override
  String toString() => 'ChatStatus($message)';
}

/// The Sources the answer cites. Archive Chat sends them once, before the
/// answer text (Paperless-ngx: after it); Document Chat sends none.
final class ChatSources extends ChatEvent {
  const ChatSources(this.sources);

  final List<ChatSource> sources;

  @override
  bool operator ==(Object other) =>
      other is ChatSources && listEquals(other.sources, sources);

  @override
  int get hashCode => Object.hashAll(sources);

  @override
  String toString() => 'ChatSources($sources)';
}

/// The code of the [ConflictError] when AI is switched off on a Paperless-ngx
/// Instance.
const chatAiDisabledCode = 'ai_disabled';

/// The answer is complete.
final class ChatDone extends ChatEvent {
  const ChatDone();

  @override
  bool operator ==(Object other) => other is ChatDone;

  @override
  int get hashCode => (ChatDone).hashCode;

  @override
  String toString() => 'ChatDone()';
}

/// The Instance failed while answering. The [message] is a free English
/// text (for example from the AI provider) and cannot be classified.
final class ChatStreamError extends ChatEvent {
  const ChatStreamError(this.message);

  final String message;

  @override
  bool operator ==(Object other) =>
      other is ChatStreamError && other.message == message;

  @override
  int get hashCode => message.hashCode;

  @override
  String toString() => 'ChatStreamError($message)';
}
