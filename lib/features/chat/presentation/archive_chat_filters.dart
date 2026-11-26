import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chat_filters.dart';
import '../data/chat_repository.dart';

/// The filters of the Archive Chat. They apply to every question asked
/// while they are set, so they can be changed before or during a chat.
/// Start empty on every new connection.
class ArchiveChatFiltersController extends Notifier<ChatFilters> {
  @override
  ChatFilters build() {
    ref.watch(chatRepositoryProvider);
    return ChatFilters.none;
  }

  void set(ChatFilters filters) => state = filters;

  void update(ChatFilters Function(ChatFilters filters) change) =>
      state = change(state);
}

/// The Archive Chat filters of the current connection.
final archiveChatFiltersProvider =
    NotifierProvider<ArchiveChatFiltersController, ChatFilters>(
      ArchiveChatFiltersController.new,
    );

/// The values the Instance accepts as Archive Chat filters. Errors are
/// shown with a retry, so they are not retried automatically.
final archiveChatFilterOptionsProvider =
    FutureProvider.autoDispose<ChatFilterOptions>((ref) async {
      final repository = ref.watch(chatRepositoryProvider);
      if (repository == null) return const ChatFilterOptions();
      return repository.filterOptions();
    }, retry: (_, _) => null);
