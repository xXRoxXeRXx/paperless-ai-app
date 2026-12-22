import '../../../core/instance/instance_client.dart';
import 'chat_event.dart';
import 'chat_filters.dart';
import 'chat_repository.dart';
import 'chat_stream_parser.dart';

/// The chats of a Paperless-AI Instance.
class PaperlessAiChatRepository implements ChatRepository {
  PaperlessAiChatRepository({required this._client});

  final InstanceClient _client;

  @override
  bool get answersFollowUps => true;

  @override
  bool get hasFilters => true;

  @override
  int? get maxQuestionLength => null;

  /// `POST /api/rag/chat`.
  @override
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

  /// `POST /api/chat/document/:id`. The Instance reports a missing Document
  /// or AI provider as an error event in the stream, not as an HTTP error.
  @override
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

  /// `GET /api/rag/filters`.
  @override
  Future<ChatFilterOptions> filterOptions() async =>
      ChatFilterOptions.parse(await _client.getJson('/api/rag/filters'));
}
