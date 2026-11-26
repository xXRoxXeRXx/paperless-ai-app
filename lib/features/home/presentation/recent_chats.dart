import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../chat/presentation/open_saved_chat.dart';
import 'overview_preview.dart';

/// How many past chats the Overview previews.
const recentChatCount = 3;

/// The latest chats kept on the device, on the Overview; tapping one
/// continues it. Shown whatever the Capabilities say, like the history.
class RecentChats extends ConsumerWidget {
  const RecentChats({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(chatHistoryProvider);
    return OverviewPreview<SavedChat>(
      title: l10n.homeRecentChats,
      onSeeAll: () => context.push(AppRoutes.chatHistory),
      items: history.whenData((chats) => chats.take(recentChatCount).toList()),
      itemBuilder: (context, chat) => _RecentChat(
        chat: chat,
        onOpen: () => openSavedChat(context, ref, chat),
      ),
      emptyText: l10n.homeRecentChatsEmpty,
      failedText: l10n.homeRecentChatsFailed,
      onRetry: () => ref.invalidate(chatHistoryProvider),
    );
  }
}

/// One past chat: its first question, its kind and when it last changed.
class _RecentChat extends StatelessWidget {
  const _RecentChat({required this.chat, required this.onOpen});

  final SavedChat chat;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = DateFormat.yMMMd(locale).format(chat.updatedAt);
    final (icon, kind) = switch (chat.key) {
      DocumentChatKey() => (
        Icons.description_outlined,
        l10n.chatHistoryDocument(date),
      ),
      ArchiveChatKey() => (Icons.forum_outlined, l10n.chatHistoryArchive(date)),
    };
    return AppListItem(
      leadingIcon: icon,
      title: chat.title,
      subtitle: kind,
      trailingIcon: Icons.chevron_right,
      onTap: onOpen,
    );
  }
}
