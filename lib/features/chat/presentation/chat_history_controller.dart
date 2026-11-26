import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../data/chat_event.dart';
import '../../../core/chat_history/chat_history_store.dart';
import 'chat_controller.dart';

export '../../../core/chat_history/chat_history_store.dart'
    show chatHistoryStoreProvider;

/// A past Archive Chat or Document Chat, as kept on the device.
@immutable
class SavedChat {
  const SavedChat({
    required this.id,
    required this.updatedAt,
    required this.messages,
    this.documentId,
  });

  /// Identifies the conversation in the history.
  final String id;

  /// The Document of a Document Chat; null for an Archive Chat.
  final int? documentId;

  /// When the last answer ended.
  final DateTime updatedAt;

  /// The questions and the answers that did not fail, oldest first.
  final List<ChatMessage> messages;

  /// The first question, which names the conversation in the list.
  String get title => messages.isEmpty ? '' : messages.first.text;

  bool get isDocumentChat => documentId != null;

  String _encode() => jsonEncode({
    'id': id,
    'documentId': ?documentId,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'messages': [
      for (final m in messages)
        {
          'role': m.role.name,
          'text': m.text,
          if (m.role == ChatRole.assistant) 'state': m.state.name,
          if (m.sources.isNotEmpty)
            'sources': [for (final s in m.sources) s.toJson()],
        },
    ],
  });

  /// Reads a record written by [_encode]; null when it is unreadable, so
  /// one damaged record never hides the others.
  static SavedChat? _decode(String record) {
    try {
      final json = jsonDecode(record);
      if (json is! Map) return null;
      final id = json['id'];
      final documentId = json['documentId'];
      final updatedAt = DateTime.tryParse('${json['updatedAt']}');
      final messages = json['messages'];
      if (id is! String || updatedAt == null || messages is! List) {
        return null;
      }
      return SavedChat(
        id: id,
        documentId: documentId is int ? documentId : null,
        updatedAt: updatedAt.toLocal(),
        messages: [for (final m in messages) ?_decodeMessage(m)],
      );
    } on FormatException {
      return null;
    }
  }

  static ChatMessage? _decodeMessage(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String) return null;
    if (json['role'] == ChatRole.user.name) return ChatMessage.question(text);
    final sources = json['sources'];
    return ChatMessage.answer(
      text: text,
      state: json['state'] == AnswerState.stopped.name
          ? AnswerState.stopped
          : AnswerState.complete,
      sources: [
        if (sources is List)
          for (final s in sources) ?ChatSource.tryParse(s),
      ],
    );
  }
}

/// The past chats kept on the device, most recent first. Lets the user
/// delete one or all of them. Disconnecting deletes them all (see
/// [ConnectionController.disconnect]).
class ChatHistoryController extends AsyncNotifier<List<SavedChat>> {
  ChatHistoryStore get _store => ref.read(chatHistoryStoreProvider);

  @override
  Future<List<SavedChat>> build() async {
    // Reloads on every connection change, so a disconnect empties it.
    if (ref.watch(instanceClientProvider) == null) return const [];
    final records = await ref.watch(chatHistoryStoreProvider).readAll();
    return _sorted([for (final r in records) ?SavedChat._decode(r)]);
  }

  /// Keeps [chat], replacing the earlier state of the same conversation.
  Future<void> save(SavedChat chat) => _serially(() async {
    final chats = await future;
    await _store.write(chat.id, chat._encode());
    state = AsyncData(_sorted([chat, ...chats.where((c) => c.id != chat.id)]));
  });

  /// Deletes the conversation with [id] from the device.
  Future<void> delete(String id) => _serially(() async {
    final chats = await future;
    await _store.delete(id);
    state = AsyncData([...chats.where((c) => c.id != id)]);
  });

  /// Deletes every conversation from the device.
  Future<void> deleteAll() => _serially(() async {
    await future;
    await _store.clear();
    state = const AsyncData([]);
  });

  /// The last change, which the next one waits for.
  Future<void> _changes = Future.value();

  /// Runs [change] after the earlier ones, so each one reads the list the
  /// one before left and none is lost.
  Future<void> _serially(Future<void> Function() change) {
    final next = _changes.then((_) => change());
    _changes = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  static List<SavedChat> _sorted(List<SavedChat> chats) =>
      chats..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
}

/// The past chats kept on the device, most recent first.
final chatHistoryProvider =
    AsyncNotifierProvider<ChatHistoryController, List<SavedChat>>(
      ChatHistoryController.new,
    );
