import 'package:flutter/foundation.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/unset.dart';
import 'chat_event.dart';
import 'chat_repository.dart';

/// Where an answer stands.
enum AnswerState {
  /// Still arriving.
  streaming,

  /// Arrived in full (also every question of the user).
  complete,

  /// The user stopped it; the text so far stays.
  stopped,

  /// It failed; see [ChatMessage.failure].
  failed,
}

/// The answer stream ended before the Instance said it was done, for
/// example because a proxy or the Instance closed the connection.
@immutable
final class ChatInterrupted {
  const ChatInterrupted();

  @override
  bool operator ==(Object other) => other is ChatInterrupted;

  @override
  int get hashCode => (ChatInterrupted).hashCode;
}

/// One message of a conversation: a question of the user or an answer of
/// the Instance.
@immutable
class ChatMessage {
  const ChatMessage.question(this.text)
    : role = ChatRole.user,
      state = AnswerState.complete,
      sources = const [],
      progress = null,
      failure = null;

  const ChatMessage.answer({
    this.text = '',
    this.state = AnswerState.streaming,
    this.sources = const [],
    this.progress,
    this.failure,
  }) : role = ChatRole.assistant;

  final ChatRole role;

  /// The question, or the answer text so far. Answers cite their [sources]
  /// with markers such as `[1]`.
  final String text;
  final AnswerState state;

  /// The Sources the answer cites (Archive Chat only).
  final List<ChatSource> sources;

  /// What the Instance is doing while the answer has no text yet, such as
  /// searching Documents. Null once the text starts.
  final ChatStatus? progress;

  /// Why the answer failed: an [InstanceError], a [ChatStreamError],
  /// [ChatNotConfiguredError] or [ChatInterrupted]. Null unless [state] is
  /// [AnswerState.failed].
  final Object? failure;

  /// This answer with the given parts changed. Pass [progress] as null to
  /// drop the progress line.
  ChatMessage copyWith({
    String? text,
    AnswerState? state,
    List<ChatSource>? sources,
    Object? progress = unset,
    Object? failure,
  }) => ChatMessage.answer(
    text: text ?? this.text,
    state: state ?? this.state,
    sources: sources ?? this.sources,
    progress: identical(progress, unset)
        ? this.progress
        : progress as ChatStatus?,
    failure: failure ?? this.failure,
  );
}

/// A conversation: the questions and answers so far, oldest first.
@immutable
class ChatConversation {
  const ChatConversation([this.messages = const []]);

  final List<ChatMessage> messages;

  /// An answer is arriving; no new question can be asked until it ends.
  bool get isAnswering =>
      messages.isNotEmpty && messages.last.state == AnswerState.streaming;

  /// There is something to read: some answer has text.
  bool get hasAnswer =>
      messages.any((m) => m.role == ChatRole.assistant && m.text.isNotEmpty);

  /// The last answer has ended (arrived, stopped or failed) and its
  /// question can be asked again in its place.
  bool get canRegenerate =>
      messages.length >= 2 &&
      messages.last.role == ChatRole.assistant &&
      !isAnswering;
}
