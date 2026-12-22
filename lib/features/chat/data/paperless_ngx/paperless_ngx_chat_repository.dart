import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../chat_event.dart';
import '../chat_filters.dart';
import '../chat_repository.dart';
import 'paperless_ngx_chat_parser.dart';

/// The chats of a Paperless-ngx Instance (3.x with AI switched on). Its one
/// endpoint takes a question and nothing else: no earlier turns and no
/// filters.
class PaperlessNgxChatRepository implements ChatRepository {
  PaperlessNgxChatRepository({required this._client});

  static const _path = '/api/documents/chat/';

  final PaperlessNgxClient _client;

  @override
  bool get answersFollowUps => false;

  @override
  bool get hasFilters => false;

  @override
  int get maxQuestionLength => 4000;

  @override
  Stream<ChatEvent> archiveChat({
    required String question,
    List<ChatTurn> history = const [],
    ChatFilters filters = ChatFilters.none,
  }) => _ask({'q': question});

  /// The Instance names the Document itself as the only reference, which
  /// is left out: the user is already looking at it.
  @override
  Stream<ChatEvent> documentChat({
    required int documentId,
    required String question,
    List<ChatTurn> history = const [],
  }) =>
      _ask({'q': question, 'document_id': documentId})
          .where((event) => event is! ChatSources);

  @override
  Future<ChatFilterOptions> filterOptions() async => const ChatFilterOptions();

  Stream<ChatEvent> _ask(Map<String, Object?> body) =>
      parsePaperlessNgxChat(_client.postForTextStream(_path, body))
          .handleError((Object error) => throw _failureOf(error));

  /// What the endpoint's plain text refusals mean; any other [error] as it
  /// is.
  static Object _failureOf(Object error) => switch (error) {
    BadRequestError(message: paperlessNgxAiDisabledMessage) =>
      const ConflictError(code: chatAiDisabledCode),
    BadRequestError(message: 'Document not found') => const NotFoundError(),
    _ => error,
  };
}
