import '../../../core/instance/instance_client.dart';
import '../../../core/instance/instance_error.dart';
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

  /// The answer to `POST` [path]. A refusal with 409 `not_configured`, for
  /// want of an AI provider, is thrown as [ChatNotConfiguredError].
  Stream<ChatEvent> _ask(String path, Map<String, Object?> body) =>
      parseChatEvents(_client.postEventStream(path, body)).handleError(
        (Object _) => throw const ChatNotConfiguredError(),
        test: (error) =>
            error is ConflictError && error.code == 'not_configured',
      );

  /// `POST /api/rag/chat`.
  @override
  Stream<ChatEvent> archiveChat({
    required String question,
    List<ChatTurn> history = const [],
    ChatFilters filters = ChatFilters.none,
  }) => _ask('/api/rag/chat', {
    'question': question,
    'history': [for (final turn in history) turn.toJson()],
    if (!filters.isEmpty) 'filters': filters.toJson(),
  });

  /// `POST /api/chat/document/:id`. The Instance reports a missing Document
  /// or AI provider as an error event in the stream, not as an HTTP error.
  /// The missing Document shows only by the status code of Paperless-ngx in
  /// the text, such as "Request failed (404)".
  @override
  Stream<ChatEvent> documentChat({
    required int documentId,
    required String question,
    List<ChatTurn> history = const [],
  }) =>
      _ask('/api/chat/document/$documentId', {
        'message': question,
        'history': [for (final turn in history) turn.toJson()],
      }).map(
        (event) => switch (event) {
          ChatStreamError(:final message) when _notFound.hasMatch(message) =>
            ChatStreamError(
              message,
              reason: ChatErrorReason.documentUnavailable,
            ),
          _ => event,
        },
      );

  static final _notFound = RegExp(r'\b404\b');

  /// `GET /api/rag/filters`.
  @override
  Future<ChatFilterOptions> filterOptions() async =>
      ChatFilterOptions.parse(await _client.getJson('/api/rag/filters'));
}
