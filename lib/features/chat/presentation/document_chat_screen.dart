import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../documents/presentation/document_detail_controller.dart';
import 'chat_controller.dart';
import 'chat_conversation_view.dart';
import 'chat_unavailable_view.dart';

/// The Document Chat: questions about one Document only, opened from its
/// detail screen. Its conversation stays when the screen closes, so coming
/// back continues it. Explains instead of offering the chat when the
/// Capabilities lack it (for example after the key lost the chat
/// permission), unless there is a conversation to read.
class DocumentChatScreen extends ConsumerWidget {
  const DocumentChatScreen({super.key, required this.documentId});

  /// The Document the questions are about.
  final int documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final title = ref.watch(documentDetailProvider(documentId)).value?.title;
    final unavailable = chatUnavailableReason(
      l10n,
      ref.watch(capabilitiesProvider).current?.documentChat,
    );
    final readable = ref.watch(
      documentChatProvider(documentId).select((chat) => chat.hasAnswer),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.chatDocumentTitle),
            if (title != null)
              Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: [
          AppIconButton(
            icon: Icons.history,
            tooltip: l10n.chatHistoryTitle,
            onPressed: () => context.push(AppRoutes.chatHistory),
          ),
        ],
      ),
      body: unavailable != null && !readable
          ? ChatUnavailableView(
              title: l10n.chatDocumentTitle,
              reason: unavailable,
            )
          : ChatConversationView(
              chat: documentChatProvider(documentId),
              unavailable: unavailable,
              emptyTitle: l10n.chatDocumentEmptyTitle,
              emptyMessage: l10n.chatDocumentEmptyBody,
              starterPrompts: [
                (icon: Icons.short_text, text: l10n.chatStarterDocumentSummary),
                (
                  icon: Icons.event_outlined,
                  text: l10n.chatStarterDocumentDates,
                ),
                (
                  icon: Icons.payments_outlined,
                  text: l10n.chatStarterDocumentAmounts,
                ),
                (
                  icon: Icons.person_outline,
                  text: l10n.chatStarterDocumentSender,
                ),
              ],
            ),
    );
  }
}
