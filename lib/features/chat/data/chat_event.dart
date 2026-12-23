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

/// What a [ChatStatus] the app knows says.
enum ChatStep {
  understanding,
  searching,
  writing,

  /// The search index is still empty; the Instance has started to fill it.
  indexEmpty,

  /// The Document is long, so only its most relevant passages are used.
  documentLong,
}

/// What the Instance is doing right now, such as searching. Transient: it
/// is replaced by the next status or by the answer text.
final class ChatStatus extends ChatEvent {
  const ChatStatus(this.message, {this.step});

  /// The English text as received.
  final String message;

  /// What [message] says; null for a text the app does not know, which is
  /// shown as received so newer Instance versions keep working.
  final ChatStep? step;

  @override
  bool operator ==(Object other) =>
      other is ChatStatus && other.message == message && other.step == step;

  @override
  int get hashCode => Object.hash(message, step);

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

/// The Instance has no AI provider to answer with (Paperless-AI).
final class ChatNotConfiguredError implements Exception {
  const ChatNotConfiguredError();

  @override
  String toString() => 'ChatNotConfiguredError';
}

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

/// Why the Instance failed while answering, where it says so reliably.
enum ChatErrorReason {
  /// It could not generate (the rest of) the answer.
  generating,

  /// No Document has anything on the question.
  noContent,

  /// The Document asked about is gone or may not be read.
  documentUnavailable,
}

/// The Instance failed while answering. The [message] is a free English
/// text (for example from the AI provider).
final class ChatStreamError extends ChatEvent {
  const ChatStreamError(this.message, {this.reason});

  final String message;

  /// What [message] means; null when it cannot be classified.
  final ChatErrorReason? reason;

  @override
  bool operator ==(Object other) =>
      other is ChatStreamError &&
      other.message == message &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(message, reason);

  @override
  String toString() => 'ChatStreamError($message)';
}
