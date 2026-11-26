import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'chat_controller.dart';
import 'chat_history_controller.dart';

/// The past Archive Chats and Document Chats kept on this device, most
/// recent first. Tapping one continues it; each can be deleted, or all at
/// once after confirming.
class ChatHistoryScreen extends ConsumerWidget {
  const ChatHistoryScreen({super.key});

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.chatDeleteAllConfirmTitle),
        content: Text(l10n.chatDeleteAllConfirmBody),
        actions: [
          AppButton(
            label: l10n.cancel,
            style: AppButtonStyle.text,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            label: l10n.chatDeleteAllButton,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(chatHistoryProvider.notifier).deleteAll();
    }
  }

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    SavedChat chat,
  ) async {
    switch (chat.key) {
      case DocumentChatKey(:final documentId):
        context.go(AppRoutes.documentChat(documentId));
      case final ArchiveChatKey key:
        await ref.read(archiveChatProvider.notifier).open(key);
        if (context.mounted) context.go(AppRoutes.archiveChat);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(chatHistoryProvider);
    final chats = history.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.chatHistoryTitle),
        actions: [
          if (chats != null && chats.isNotEmpty)
            AppIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: l10n.chatDeleteAll,
              onPressed: () => _confirmDeleteAll(context, ref),
            ),
        ],
      ),
      body: switch (history) {
        AsyncValue(value: final chats?) when chats.isEmpty => AppStateView(
          icon: Icons.history,
          title: l10n.chatHistoryEmptyTitle,
          message: l10n.chatHistoryEmptyBody,
        ),
        AsyncValue(value: final chats?) => ListView.builder(
          itemCount: chats.length,
          itemBuilder: (context, index) => _PastChat(
            chat: chats[index],
            onOpen: () => _open(context, ref, chats[index]),
            onDelete: () =>
                ref.read(chatHistoryProvider.notifier).delete(chats[index].key),
          ),
        ),
        AsyncValue(:final error?) => AppStateView.error(
          title: l10n.chatHistoryTitle,
          message: errorText(l10n, error),
          actionLabel: l10n.documentsTryAgain,
          onAction: () => ref.invalidate(chatHistoryProvider),
        ),
        _ => const AppStateView.loading(),
      },
    );
  }
}

/// One past chat: its first question, its kind and when it last changed.
class _PastChat extends StatelessWidget {
  const _PastChat({
    required this.chat,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedChat chat;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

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
      onTap: onOpen,
      trailing: AppIconButton(
        icon: Icons.delete_outline,
        tooltip: l10n.chatDelete,
        onPressed: onDelete,
      ),
    );
  }
}
