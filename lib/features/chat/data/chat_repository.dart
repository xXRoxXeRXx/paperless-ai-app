import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import 'chat_event.dart';
import 'chat_filters.dart';
import 'chat_stream_parser.dart';

/// Who wrote a turn of a conversation.
enum ChatRole { user, assistant }

/// One earlier turn of a conversation, sent along so the Instance can
/// answer follow-up questions.
@immutable
class ChatTurn {
  const ChatTurn(this.role, this.content);

  final ChatRole role;
  final String content;

  Map<String, Object?> toJson() => {'role': role.name, 'content': content};

  @override
  bool operator ==(Object other) =>
      other is ChatTurn && other.role == role && other.content == content;

  @override
  int get hashCode => Object.hash(role, content);
}

/// Asks the Instance's chat endpoints. Every answer arrives as a stream of
/// [ChatEvent]s; cancelling its subscription stops the answer and closes
/// the connection.
class ChatRepository {
  ChatRepository({required this._client});

  /// The Instance accepts at most this many earlier turns per question.
  static const maxHistory = 50;

  final InstanceClient _client;

  /// `POST /api/rag/chat`: an Archive Chat question across every Document
  /// the API Key may read. Pass at most [maxHistory] earlier turns, without
  /// the question itself. Non-empty [filters] narrow the Documents the
  /// answer may draw on.
  Stream<ChatEvent> archiveChat({
    required String question,
    List<ChatTurn> history = const [],
    ChatFilters filters = ChatFilters.none,
  }) => parseChatEvents(
    _client.postEventStream('/api/rag/chat', {
      'question': question,
      'history': [for (final turn in history) turn.toJson()],
      if (!filters.isEmpty) 'filters': filters.toJson(),
    }),
  );

  /// `POST /api/chat/document/:id`: a Document Chat question about the
  /// Document [documentId] only. Pass at most [maxHistory] earlier turns of
  /// the same conversation, without the question itself. The Instance
  /// reports a missing Document or AI provider as an error event in the
  /// stream, not as an HTTP error.
  Stream<ChatEvent> documentChat({
    required int documentId,
    required String question,
    List<ChatTurn> history = const [],
  }) => parseChatEvents(
    _client.postEventStream('/api/chat/document/$documentId', {
      'message': question,
      'history': [for (final turn in history) turn.toJson()],
    }),
  );

  /// `GET /api/rag/filters`: the values the Instance accepts as Archive
  /// Chat filters.
  Future<ChatFilterOptions> filterOptions() async =>
      ChatFilterOptions.parse(await _client.getJson('/api/rag/filters'));
}

/// The repository for the current connection; null while disconnected.
final chatRepositoryProvider = Provider<ChatRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  return client == null ? null : ChatRepository(client: client);
});
