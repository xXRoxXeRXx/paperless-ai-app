import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error.dart';
import '../data/chat_event.dart';
import '../data/chat_repository.dart';
import 'archive_chat_filters.dart';
import 'chat_history_controller.dart';

export '../data/chat_repository.dart' show ChatRole;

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
  /// "Searching documents…". Null once the text starts.
  final String? progress;

  /// Why the answer failed: an [InstanceError], a [ChatStreamError] or
  /// [ChatInterrupted]. Null unless [state] is [AnswerState.failed].
  final Object? failure;

  ChatMessage _copyWith({
    String? text,
    AnswerState? state,
    List<ChatSource>? sources,
    String? Function()? progress,
    Object? failure,
  }) => ChatMessage.answer(
    text: text ?? this.text,
    state: state ?? this.state,
    sources: sources ?? this.sources,
    progress: progress == null ? this.progress : progress(),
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

  /// The last answer failed and its question can be asked again.
  bool get canRetry =>
      messages.length >= 2 && messages.last.state == AnswerState.failed;
}

/// Runs one conversation with the Instance: sends questions with the
/// earlier turns, builds each answer from the streamed events, and lets
/// the user stop an answer or retry a failed one.
///
/// Every ended answer is kept in the chat history on the device
/// ([chatHistoryProvider]), so the conversation can be continued later.
/// Deleting it from the history empties it here too.
///
/// Archive Chat and Document Chat differ only in the endpoint and in how
/// their conversations are named in the history, so a subclass supplies
/// [openAnswer] and [newHistoryId] and the rest is shared.
abstract class ChatController extends Notifier<ChatConversation> {
  StreamSubscription<ChatEvent>? _subscription;
  Completer<void>? _answered;

  /// The id of this conversation in the history; null until it is first
  /// kept or restored.
  String? _historyId;
  Future<void> _restoring = Future.value();

  /// Starts the answer to [question] at the Instance; null while
  /// disconnected.
  @protected
  Stream<ChatEvent>? openAnswer(String question, List<ChatTurn> history);

  /// The id under which a new conversation is kept in the history.
  @protected
  String newHistoryId();

  /// What an error the Instance sent while answering means, where its
  /// text tells reliably; otherwise [error] itself.
  @protected
  Object failureOf(ChatStreamError error) => error;

  /// The Document a Document Chat is about; null for an Archive Chat.
  @protected
  int? get historyDocumentId => null;

  @override
  ChatConversation build() {
    _subscription = null;
    _historyId = null;
    _restoring = Future.value();
    ref.onDispose(() => _subscription?.cancel());
    ref.listen(chatHistoryProvider, (previous, next) {
      final id = _historyId;
      bool keeps(AsyncValue<List<SavedChat>>? h) =>
          h?.value?.any((c) => c.id == id) ?? false;
      if (id != null && keeps(previous) && !keeps(next)) {
        unawaited(forgetAndStartNew());
      }
    });
    return const ChatConversation();
  }

  /// Completes when the conversation kept in the history has been loaded.
  Future<void> get restored => _restoring;

  /// Loads the conversation with [id] from the history, replacing the
  /// current one; when [onlyIfEmpty], only while nothing has been asked
  /// yet. Nothing happens when the history has no such conversation.
  @protected
  Future<void> restore(String id, {bool onlyIfEmpty = false}) =>
      _restoring = () async {
        final chats = await ref.read(chatHistoryProvider.future);
        final saved = chats.where((c) => c.id == id).firstOrNull;
        if (!ref.mounted || saved == null) return;
        if (onlyIfEmpty && state.messages.isNotEmpty) return;
        await _cancelAnswer();
        _historyId = id;
        state = ChatConversation(saved.messages);
      }();

  /// Starts an empty conversation that is kept under a new id. Stops an
  /// arriving answer.
  @protected
  Future<void> forgetAndStartNew() async {
    await _cancelAnswer();
    _historyId = null;
    if (ref.mounted) state = const ChatConversation();
  }

  Future<void> _cancelAnswer() async {
    final subscription = _subscription;
    _subscription = null;
    _answered?.complete();
    _answered = null;
    await subscription?.cancel();
  }

  /// Asks [question] (trimmed; blank is ignored). Does nothing while an
  /// answer is arriving. Completes when the answer has ended and is kept.
  Future<void> ask(String question) async {
    await _restoring;
    final text = question.trim();
    if (text.isEmpty || state.isAnswering) return;
    await _send(text, state.messages);
  }

  /// Asks the question of a failed answer again, with the same history.
  Future<void> retry() async {
    if (!state.canRetry) return;
    final messages = state.messages;
    final question = messages[messages.length - 2].text;
    await _send(question, messages.sublist(0, messages.length - 2));
  }

  /// Stops the arriving answer and closes the connection. The text so far
  /// stays.
  Future<void> stop() async {
    if (!state.isAnswering) return;
    final subscription = _subscription;
    _subscription = null;
    _update(
      (answer) =>
          answer._copyWith(state: AnswerState.stopped, progress: () => null),
    );
    _complete();
    await subscription?.cancel();
  }

  Future<void> _send(String question, List<ChatMessage> earlier) {
    final history = _historyOf(earlier);
    state = ChatConversation([
      ...earlier,
      ChatMessage.question(question),
      const ChatMessage.answer(),
    ]);
    final answered = _answered = Completer<void>();
    final stream = openAnswer(question, history);
    if (stream == null) {
      _fail(const UnreachableError());
      return answered.future;
    }
    late final StreamSubscription<ChatEvent> subscription;
    bool current() => identical(_subscription, subscription);
    subscription = stream.listen(
      (event) {
        if (current()) _apply(event);
      },
      onError: (Object error) {
        if (current()) _fail(error);
      },
      onDone: () {
        if (current()) _fail(const ChatInterrupted());
      },
      cancelOnError: true,
    );
    _subscription = subscription;
    return answered.future;
  }

  void _apply(ChatEvent event) {
    switch (event) {
      case ChatStatus(:final message):
        _update(
          (a) => a.text.isEmpty ? a._copyWith(progress: () => message) : a,
        );
      case ChatSources(:final sources):
        _update((a) => a._copyWith(sources: sources));
      case ChatDelta(text: final delta):
        _update((a) => a._copyWith(text: a.text + delta, progress: () => null));
      case ChatDone():
        _subscription = null;
        _update(
          (a) => a._copyWith(state: AnswerState.complete, progress: () => null),
        );
        _complete();
      case ChatStreamError():
        _fail(failureOf(event));
    }
  }

  void _fail(Object failure) {
    _subscription = null;
    _update(
      (a) => a._copyWith(
        state: AnswerState.failed,
        failure: failure,
        progress: () => null,
      ),
    );
    _complete();
  }

  void _complete() {
    final answered = _answered;
    _answered = null;
    _keep().whenComplete(() => answered?.complete());
  }

  /// Keeps the conversation in the history: every question with its
  /// answer, except those whose answer failed.
  Future<void> _keep() async {
    if (!ref.mounted) return;
    final messages = state.messages;
    final kept = [
      for (var i = 0; i + 1 < messages.length; i += 2)
        if (messages[i + 1].state
            case AnswerState.complete || AnswerState.stopped) ...[
          messages[i],
          messages[i + 1],
        ],
    ];
    if (kept.isEmpty) return;
    final id = _historyId ??= newHistoryId();
    try {
      await ref
          .read(chatHistoryProvider.notifier)
          .save(
            SavedChat(
              id: id,
              documentId: historyDocumentId,
              updatedAt: DateTime.now(),
              messages: kept,
            ),
          );
    } catch (error) {
      // Not being able to keep it must not break the conversation.
      debugPrint('Could not keep the chat: ${error.runtimeType}');
    }
  }

  /// Replaces the last message (the arriving answer) with [change] of it.
  void _update(ChatMessage Function(ChatMessage answer) change) {
    final messages = state.messages;
    state = ChatConversation([
      ...messages.take(messages.length - 1),
      change(messages.last),
    ]);
  }

  /// The turns sent along with a question: every question and every answer
  /// with text that did not fail, at most the latest
  /// [ChatRepository.maxHistory].
  static List<ChatTurn> _historyOf(List<ChatMessage> messages) {
    final turns = [
      for (final m in messages)
        if (m.text.isNotEmpty && m.state != AnswerState.failed)
          ChatTurn(m.role, m.text),
    ];
    final skip = turns.length - ChatRepository.maxHistory;
    return skip > 0 ? turns.sublist(skip) : turns;
  }
}

/// The Archive Chat: questions across every Document the API Key may
/// read. Starts empty on every new connection; past Archive Chats can be
/// opened from the history and continued.
class ArchiveChatController extends ChatController {
  @override
  ChatConversation build() {
    ref.watch(chatRepositoryProvider);
    return super.build();
  }

  /// Continues the past Archive Chat with [id] from the history.
  Future<void> open(String id) => restore(id);

  /// Starts a new, empty Archive Chat; the current one stays in the
  /// history.
  Future<void> startNew() => forgetAndStartNew();

  @override
  String newHistoryId() => 'archive-${DateTime.now().microsecondsSinceEpoch}';

  @override
  Stream<ChatEvent>? openAnswer(String question, List<ChatTurn> history) => ref
      .read(chatRepositoryProvider)
      ?.archiveChat(
        question: question,
        history: history,
        filters: ref.read(archiveChatFiltersProvider),
      );
}

/// The Archive Chat conversation of the current connection.
final archiveChatProvider =
    NotifierProvider<ArchiveChatController, ChatConversation>(
      ArchiveChatController.new,
    );

/// The Document Chat about one Document: questions about that Document
/// only. Each Document keeps its own conversation in the history, so
/// coming back to it, also after a restart, continues it.
class DocumentChatController extends ChatController {
  DocumentChatController(this.documentId);

  /// The Document this conversation is about.
  final int documentId;

  @override
  ChatConversation build() {
    ref.watch(chatRepositoryProvider);
    final conversation = super.build();
    restore(newHistoryId(), onlyIfEmpty: true);
    return conversation;
  }

  @override
  String newHistoryId() => 'document-$documentId';

  @override
  int? get historyDocumentId => documentId;

  /// The Instance reports a Document it cannot find with the status code
  /// of Paperless-ngx in its text, such as "Request failed (404)".
  @override
  Object failureOf(ChatStreamError error) =>
      RegExp(r'\b404\b').hasMatch(error.message)
      ? const NotFoundError()
      : error;

  @override
  Stream<ChatEvent>? openAnswer(String question, List<ChatTurn> history) => ref
      .read(chatRepositoryProvider)
      ?.documentChat(
        documentId: documentId,
        question: question,
        history: history,
      );
}

/// The Document Chat conversation about the Document with the given id,
/// for the current connection. Not disposed when unwatched, so returning
/// to a Document continues its conversation.
final documentChatProvider =
    NotifierProvider.family<DocumentChatController, ChatConversation, int>(
      DocumentChatController.new,
    );
