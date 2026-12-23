import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/connection_controller.dart';
import '../../../core/instance/instance_connection.dart';
import 'chat_event.dart';
import 'chat_filters.dart';
import 'paperless_ai_chat_repository.dart';
import 'paperless_ngx/paperless_ngx_chat_repository.dart';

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
abstract interface class ChatRepository {
  /// At most this many earlier turns go along with a question.
  static const maxHistory = 50;

  /// Whether the Instance takes the earlier turns into account, so
  /// follow-up questions work. Otherwise every question stands alone and
  /// `history` is not sent.
  bool get answersFollowUps;

  /// Whether Archive Chat questions can be narrowed with filters. Otherwise
  /// `filters` are not sent and [filterOptions] is empty.
  bool get hasFilters;

  /// How many characters a question may have; null without a limit.
  int? get maxQuestionLength;

  /// An Archive Chat question across every Document the user may read. Pass
  /// at most [maxHistory] earlier turns, without the question itself.
  /// Non-empty [filters] narrow the Documents the answer may draw on.
  Stream<ChatEvent> archiveChat({
    required String question,
    List<ChatTurn> history = const [],
    ChatFilters filters = ChatFilters.none,
  });

  /// A Document Chat question about the Document [documentId] only. Pass at
  /// most [maxHistory] earlier turns of the same conversation, without the
  /// question itself.
  Stream<ChatEvent> documentChat({
    required int documentId,
    required String question,
    List<ChatTurn> history = const [],
  });

  /// The values the Instance accepts as Archive Chat filters.
  Future<ChatFilterOptions> filterOptions();
}

/// The repository for the current connection; null while disconnected.
final chatRepositoryProvider = Provider<ChatRepository?>((ref) {
  return switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection(:final client) => PaperlessAiChatRepository(
      client: client,
    ),
    PaperlessNgxConnection(:final client) => PaperlessNgxChatRepository(
      client: client,
    ),
    null => null,
  };
});
