import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_client.dart';
import 'chat_event.dart';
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
  /// the question itself.
  Stream<ChatEvent> archiveChat({
    required String question,
    List<ChatTurn> history = const [],
  }) => parseChatEvents(
    _client.postEventStream('/api/rag/chat', {
      'question': question,
      'history': [for (final turn in history) turn.toJson()],
    }),
  );
}

/// The repository for the current connection; null while disconnected.
final chatRepositoryProvider = Provider<ChatRepository?>((ref) {
  final client = ref.watch(instanceClientProvider);
  return client == null ? null : ChatRepository(client: client);
});
