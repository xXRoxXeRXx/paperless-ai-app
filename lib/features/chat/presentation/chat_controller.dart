import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock/now.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../data/chat_event.dart';
import '../data/chat_message.dart';
import '../data/chat_repository.dart';
import 'archive_chat_filters.dart';
import 'chat_history_controller.dart';
import 'chat_text.dart';

export '../data/chat_message.dart';
export '../data/chat_repository.dart' show ChatRole;

/// Runs one conversation with the Instance: sends questions with the
/// earlier turns, builds each answer from the streamed events, and lets
/// the user stop an answer or ask for the latest one again.
///
/// Every ended answer is kept in the chat history on the device
/// ([chatHistoryProvider]), so the conversation can be continued later.
/// Deleting it from the history empties it here too.
///
/// Archive Chat and Document Chat differ only in the endpoint and in how
/// their conversations are named in the history, so a subclass supplies
/// [openAnswer] and [newHistoryKey] and the rest is shared.
abstract class ChatController extends Notifier<ChatConversation> {
  StreamSubscription<ChatEvent>? _subscription;
  Completer<void>? _answered;

  /// Whether the in-flight answer is replacing an earlier answer via
  /// [regenerate].
  bool _regenerating = false;

  /// The conversation shown; replaced, never changed, when another one
  /// starts or is restored, so a save still running keeps its own.
  late _Conversation _current;

  /// The Account whose Instance this controller talks to.
  late String _accountId;
  Future<void> _restoring = Future.value();

  /// The saves of ended answers, one after the other, so a conversation
  /// started meanwhile picks its key once the earlier one is kept.
  Future<void> _keeping = Future.value();

  /// Starts the answer to [question] at the Instance; null while
  /// disconnected.
  @protected
  Stream<ChatEvent>? openAnswer(String question, List<ChatTurn> history);

  /// The key under which a new conversation is kept in the history.
  @protected
  ChatKey newHistoryKey();

  /// What an error the Instance sent while answering means, where its
  /// text tells reliably; otherwise [error] itself.
  @protected
  Object failureOf(ChatStreamError error) => error;

  @override
  ChatConversation build() {
    _subscription = null;
    _regenerating = false;
    _accountId = ref.watch(activeAccountIdProvider);
    _current = _Conversation(_accountId);
    _restoring = Future.value();
    _keeping = Future.value();
    ref.onDispose(() => _subscription?.cancel());
    ref.listen(chatHistoryProvider, (previous, next) {
      final key = _current.key;
      bool keeps(AsyncValue<List<SavedChat>>? h) =>
          h?.value?.any((c) => c.key == key) ?? false;
      if (key != null && keeps(previous) && !keeps(next)) {
        unawaited(forgetAndStartNew());
      }
    });
    return const ChatConversation();
  }

  /// Completes when the conversation kept in the history has been loaded.
  Future<void> get restored => _restoring;

  /// Loads the conversation with [key] from the history, replacing the
  /// current one; when [onlyIfEmpty], only while nothing has been asked
  /// yet. Nothing happens when the history has no such conversation.
  @protected
  Future<void> restore(ChatKey key, {bool onlyIfEmpty = false}) =>
      _restoring = () async {
        final chats = await ref.read(chatHistoryProvider.future);
        final saved = chats.where((c) => c.key == key).firstOrNull;
        if (!ref.mounted || saved == null) return;
        if (onlyIfEmpty && state.messages.isNotEmpty) return;
        await _cancelAnswer();
        if (!ref.mounted) return;
        _current = _Conversation(_accountId, key);
        state = ChatConversation(saved.messages);
      }();

  /// Starts an empty conversation that is kept under a new key. Stops an
  /// arriving answer.
  @protected
  Future<void> forgetAndStartNew() async {
    await _cancelAnswer();
    _current = _Conversation(_accountId);
    if (ref.mounted) state = const ChatConversation();
  }

  Future<void> _cancelAnswer() async {
    final subscription = _subscription;
    _subscription = null;
    _regenerating = false;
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

  /// Asks the question of the latest answer (arrived, stopped or failed)
  /// again with the same earlier turns. The new answer replaces that
  /// question and answer in live state immediately, and in the history on
  /// the device only once the new answer completes (or is stopped with
  /// text), so a failed regenerate never loses a previously saved answer.
  Future<void> regenerate() async {
    if (!state.canRegenerate) return;
    final messages = state.messages;
    final question = messages[messages.length - 2].text;
    _regenerating = true;
    await _send(question, messages.sublist(0, messages.length - 2));
  }

  /// Stops the arriving answer and closes the connection. The text so far
  /// stays.
  Future<void> stop() async {
    if (!state.isAnswering) return;
    final subscription = _subscription;
    _subscription = null;
    _update(
      (answer) => answer.copyWith(state: AnswerState.stopped, progress: null),
    );
    final keepInHistory = !_regenerating || state.messages.last.text.isNotEmpty;
    _complete(save: keepInHistory);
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
        _update((a) => a.text.isEmpty ? a.copyWith(progress: message) : a);
      case ChatSources(:final sources):
        _update((a) => a.copyWith(sources: sources));
      case ChatDelta(text: final delta):
        _update((a) => a.copyWith(text: a.text + delta, progress: null));
      case ChatDone():
        _subscription = null;
        _update((a) => a.copyWith(state: AnswerState.complete, progress: null));
        _complete();
      case ChatStreamError():
        _fail(failureOf(event));
    }
  }

  void _fail(Object failure) {
    _subscription = null;
    _update(
      (a) => a.copyWith(
        state: AnswerState.failed,
        failure: failure,
        progress: null,
      ),
    );
    _complete(save: false);
  }

  void _complete({bool save = true}) {
    final answered = _answered;
    _answered = null;
    _regenerating = false;
    if (!save) {
      answered?.complete();
      return;
    }
    final conversation = _current;
    final kept = _keptMessages();
    _keeping = _keeping.then((_) => _keep(conversation, kept));
    _keeping.whenComplete(() => answered?.complete());
  }

  /// Every question with its answer, except those whose answer failed.
  List<ChatMessage> _keptMessages() {
    final messages = state.messages;
    return [
      for (var i = 0; i + 1 < messages.length; i += 2)
        if (messages[i + 1].state
            case AnswerState.complete || AnswerState.stopped) ...[
          messages[i],
          messages[i + 1],
        ],
    ];
  }

  /// Keeps [kept] of [conversation] in the history, under its key; one
  /// started or restored since then does not take it over. Dropped once
  /// another Account is active, so it never lands in that one's history.
  Future<void> _keep(_Conversation conversation, List<ChatMessage> kept) async {
    bool current() =>
        ref.mounted &&
        ref.read(activeAccountIdProvider) == conversation.accountId;
    if (kept.isEmpty || !current()) return;
    // Read up front: the save may fail after this controller is disposed.
    final logger = ref.read(appLoggerProvider);
    try {
      if (conversation.key == null) {
        // A new key avoids those of the chats kept already.
        await ref.read(chatHistoryProvider.future);
        if (!current()) return;
      }
      final key = conversation.key ??= newHistoryKey();
      await ref
          .read(chatHistoryProvider.notifier)
          .save(
            SavedChat(
              key: key,
              updatedAt: ref.read(nowProvider)(),
              messages: kept,
            ),
          );
    } catch (error) {
      // Not being able to keep it must not break the conversation.
      unawaited(
        logger.warning(
          'chat',
          'Could not keep the chat on the device',
          detail: describeErrorForLog(error),
        ),
      );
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

/// One conversation of a [ChatController], the Account it belongs to and
/// its key in the history: null until it is first kept, or the key it was
/// restored from.
class _Conversation {
  _Conversation(this.accountId, [this.key]);

  final String accountId;
  ChatKey? key;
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

  /// Continues the past Archive Chat with [key] from the history.
  Future<void> open(ArchiveChatKey key) => restore(key);

  /// Starts a new, empty Archive Chat; the current one stays in the
  /// history.
  Future<void> startNew() => forgetAndStartNew();

  @override
  ChatKey newHistoryKey() => ArchiveChatKey.next(
    ref.read(nowProvider)(),
    avoiding: [
      for (final chat in ref.read(chatHistoryProvider).value ?? const [])
        chat.key,
    ],
  );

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
    restore(newHistoryKey(), onlyIfEmpty: true);
    return conversation;
  }

  @override
  ChatKey newHistoryKey() => DocumentChatKey(documentId);

  @override
  Object failureOf(ChatStreamError error) => classifyDocumentChatFailure(error);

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
