import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chat_event.dart';
import 'chat_message.dart';
import 'chat_repository.dart';

/// Identifies a conversation in the chat history and says which kind it
/// is: an Archive Chat or the Document Chat about one Document.
@immutable
sealed class ChatKey {
  const ChatKey();

  /// The key as stored on the device.
  String get id;

  /// Reads a key written as [id]; null when it is no key.
  static ChatKey? tryParse(String id) {
    if (id.startsWith(DocumentChatKey._prefix)) {
      final documentId = int.tryParse(
        id.substring(DocumentChatKey._prefix.length),
      );
      return documentId == null ? null : DocumentChatKey(documentId);
    }
    if (id.startsWith(ArchiveChatKey._prefix)) return ArchiveChatKey._(id);
    return null;
  }

  @override
  bool operator ==(Object other) => other is ChatKey && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => id;
}

/// One of any number of Archive Chats.
final class ArchiveChatKey extends ChatKey {
  const ArchiveChatKey._(this.id);

  /// A key no earlier Archive Chat has.
  factory ArchiveChatKey.next(
    DateTime now, {
    Iterable<ChatKey> avoiding = const [],
  }) {
    final taken = {for (final key in avoiding) key.id};
    var stamp = now.microsecondsSinceEpoch;
    while (taken.contains('$_prefix$stamp')) {
      stamp++;
    }
    return ArchiveChatKey._('$_prefix$stamp');
  }

  static const _prefix = 'archive-';

  @override
  final String id;
}

/// The Document Chat about one Document; each Document has one.
final class DocumentChatKey extends ChatKey {
  const DocumentChatKey(this.documentId);

  static const _prefix = 'document-';

  final int documentId;

  @override
  String get id => '$_prefix$documentId';
}

/// A past Archive Chat or Document Chat, as kept on the device.
///
/// [encode] and [decode] define the record format. It belongs to the app
/// alone and has nothing to do with how an Instance writes its answers.
/// Records of earlier versions must stay readable, so keep its keys.
@immutable
class SavedChat {
  const SavedChat({
    required this.key,
    required this.updatedAt,
    required this.messages,
  });

  /// Identifies the conversation in the history.
  final ChatKey key;

  /// When the last answer ended.
  final DateTime updatedAt;

  /// The questions and the answers that did not fail, oldest first.
  final List<ChatMessage> messages;

  /// The first question, which names the conversation in the list.
  String get title => messages.isEmpty ? '' : messages.first.text;

  /// This conversation as a record for the device.
  String encode() => jsonEncode({
    'id': key.id,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'messages': [
      for (final m in messages)
        {
          'role': m.role.name,
          'text': m.text,
          if (m.role == ChatRole.assistant) 'state': m.state.name,
          if (m.sources.isNotEmpty)
            'sources': [for (final s in m.sources) _encodeSource(s)],
        },
    ],
  });

  /// Reads a record written by [encode]; null when it is unreadable, so
  /// one damaged record never hides the others.
  static SavedChat? decode(String record) {
    try {
      final json = jsonDecode(record);
      if (json is! Map) return null;
      final id = json['id'];
      final key = id is String ? ChatKey.tryParse(id) : null;
      final updatedAt = DateTime.tryParse('${json['updatedAt']}');
      final messages = json['messages'];
      if (key == null || updatedAt == null || messages is! List) {
        return null;
      }
      return SavedChat(
        key: key,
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
          for (final s in sources) ?_decodeSource(s),
      ],
    );
  }

  static Map<String, Object?> _encodeSource(ChatSource source) => {
    'n': source.number,
    'documentId': source.documentId,
    'title': source.title,
    'correspondent': ?source.correspondent,
    'documentType': ?source.documentType,
    'created': ?source.created?.toIso8601String(),
    'tags': source.tags,
    'snippet': source.snippet,
    'score': source.score,
    'page': ?source.page,
    if (!source.citedInText) 'citedInText': false,
  };

  /// Null when [json] lacks a number or Document id.
  static ChatSource? _decodeSource(Object? json) {
    if (json is! Map) return null;
    final number = json['n'];
    final documentId = json['documentId'];
    if (number is! int || documentId is! int) return null;
    String? text(String key) => switch (json[key]) {
      final String value => value,
      _ => null,
    };
    final tags = json['tags'];
    return ChatSource(
      number: number,
      documentId: documentId,
      title: text('title') ?? '',
      correspondent: text('correspondent'),
      documentType: text('documentType'),
      created: DateTime.tryParse(text('created') ?? ''),
      tags: [if (tags is List) ...tags.whereType<String>()],
      snippet: text('snippet') ?? '',
      score: switch (json['score']) {
        final num score => score.toDouble(),
        _ => 0,
      },
      page: switch (json['page']) {
        final int page when page > 0 => page,
        _ => null,
      },
      citedInText: json['citedInText'] != false,
    );
  }
}
