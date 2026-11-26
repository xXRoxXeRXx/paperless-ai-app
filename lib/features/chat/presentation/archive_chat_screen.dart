import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'archive_chat_filter_chips.dart';
import 'archive_chat_filter_sheet.dart';
import 'chat_controller.dart';
import 'chat_conversation_view.dart';

/// The Archive Chat: questions across every Document the API Key may
/// read. Explains instead of offering the chat when the Capabilities lack
/// it (for example after the key lost the chat permission). Filters from
/// the app bar narrow the questions; the active ones show as chips above
/// the conversation.
class ArchiveChatScreen extends ConsumerWidget {
  const ArchiveChatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final access = ref.watch(capabilitiesProvider).value?.archiveChat;
    final unavailable = access == null
        ? null
        : unavailableReasonText(
            l10n,
            access,
            missingPermission: l10n.accessChatMissingPermission,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.homeArchiveChat),
        actions: [
          if (unavailable == null)
            AppIconButton(
              icon: Icons.tune,
              tooltip: l10n.filterOpen,
              onPressed: () => showArchiveChatFilterSheet(context),
            ),
          if (unavailable == null)
            AppIconButton(
              icon: Icons.add_comment_outlined,
              tooltip: l10n.chatNew,
              onPressed: () =>
                  ref.read(archiveChatProvider.notifier).startNew(),
            ),
          AppIconButton(
            icon: Icons.history,
            tooltip: l10n.chatHistoryTitle,
            onPressed: () => context.push(AppRoutes.chatHistory),
          ),
        ],
      ),
      body: unavailable != null
          ? AppStateView(
              icon: Icons.block,
              title: l10n.homeArchiveChat,
              message: unavailable,
            )
          : Column(
              children: [
                const ArchiveChatFilterChips(),
                Expanded(
                  child: ChatConversationView(
                    chat: archiveChatProvider,
                    emptyTitle: l10n.chatEmptyTitle,
                    emptyMessage: l10n.chatEmptyBody,
                  ),
                ),
              ],
            ),
    );
  }
}
