import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/widgets/app_segmented_list.dart';
import 'chat_history_controller.dart';
import 'open_saved_chat.dart';
import 'saved_chat_kind.dart';

/// The past Archive Chats and Document Chats kept on this device, most
/// recent first, as a Material 3 segmented list. Tapping one continues
/// it; swiping one away deletes it, with a moment to undo; all go at once
/// after confirming.
class ChatHistoryScreen extends ConsumerWidget {
  const ChatHistoryScreen({super.key});

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.chatDeleteAllConfirmTitle,
      body: l10n.chatDeleteAllConfirmBody,
      confirmLabel: l10n.chatDeleteAllButton,
    );
    if (confirmed) {
      await ref.read(chatHistoryProvider.notifier).deleteAll();
    }
  }

  /// Deletes [chat] and offers to bring it back. Returns true once the
  /// serialized delete has updated state so [Dismissible] never outlives it.
  Future<bool> _delete(
    BuildContext context,
    WidgetRef ref,
    SavedChat chat,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final history = ref.read(chatHistoryProvider.notifier);
    await history.delete(chat.key);
    if (messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.chatDeleted),
            action: SnackBarAction(
              label: l10n.chatUndoDelete,
              onPressed: () => history.save(chat),
            ),
          ),
        );
    }
    return true;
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
          padding: listPagePadding.copyWith(
            top: AppSpacingTokens.sm,
            bottom: AppSpacingTokens.md,
          ),
          itemCount: chats.length,
          itemBuilder: (context, index) => appListSegment(
            index: index,
            count: chats.length,
            child: _PastChat(
              key: ValueKey(chats[index].key),
              chat: chats[index],
              onOpen: () => openSavedChat(context, ref, chats[index]),
              onDelete: () => _delete(context, ref, chats[index]),
            ),
          ),
        ),
        AsyncValue(:final error?) => AppStateView.error(
          title: l10n.chatHistoryTitle,
          message: errorText(l10n, error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(chatHistoryProvider),
        ),
        _ => const AppStateView.loading(),
      },
    );
  }
}

/// One past chat: a tonal icon for its kind, its first question, its kind
/// and when it last changed. Swiped towards the start, it is deleted;
/// screen readers offer the same as an action.
class _PastChat extends StatelessWidget {
  const _PastChat({
    super.key,
    required this.chat,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedChat chat;
  final VoidCallback onOpen;
  final Future<bool> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final (:icon, :tone, :label) = savedChatKind(context, chat);
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: l10n.chatDelete): () {
          onDelete();
        },
      },
      child: Dismissible(
        key: ValueKey(chat.key),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => onDelete(),
        background: ColoredBox(
          color: colors.error,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                end: AppSpacingTokens.lg,
              ),
              child: Icon(Icons.delete_outline, color: colors.onError),
            ),
          ),
        ),
        child: AppListItem(
          leading: AppListLeading.tonalIcon(icon, tone: tone),
          title: chat.title,
          subtitle: label,
          titleMaxLines: 1,
          subtitleMaxLines: 1,
          trailing: const AppListTrailing.icon(Icons.chevron_right),
          onTap: onOpen,
        ),
      ),
    );
  }
}
