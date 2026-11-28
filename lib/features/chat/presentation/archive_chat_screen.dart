import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'archive_chat_filter_chips.dart';
import 'archive_chat_filter_sheet.dart';
import 'chat_controller.dart';
import 'chat_conversation_view.dart';
import 'chat_unavailable_view.dart';

/// The Archive Chat: questions across every Document the API Key may
/// read. Explains instead of offering the chat when the Capabilities lack
/// it (for example after the key lost the chat permission). Messages scroll
/// edge-to-edge behind a semi-transparent status bar while the trailing
/// actions (filters, new chat, history) stay sticky at the top right.
class ArchiveChatScreen extends ConsumerWidget {
  const ArchiveChatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final brightness = theme.brightness;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: brightness,
    );
    final unavailable = chatUnavailableReason(
      l10n,
      ref.watch(capabilitiesProvider).value?.archiveChat,
    );
    // Nothing to start anew until a conversation has begun.
    final started = ref.watch(
      archiveChatProvider.select((chat) => chat.messages.isNotEmpty),
    );
    final topInset = statusBarHeight + kToolbarHeight;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        body: Stack(
          children: [
            if (unavailable != null)
              Padding(
                padding: EdgeInsets.only(top: topInset),
                child: ChatUnavailableView(
                  title: l10n.homeArchiveChat,
                  reason: unavailable,
                ),
              )
            else
              ChatConversationView(
                chat: archiveChatProvider,
                topPadding: topInset,
                header: const ArchiveChatFilterChips(),
                emptyTitle: l10n.chatEmptyTitle,
                emptyMessage: l10n.chatEmptyBody,
                starterPrompts: [
                  (
                    icon: Icons.receipt_long_outlined,
                    text: l10n.chatStarterArchiveOpenBills,
                  ),
                  (
                    icon: Icons.bolt_outlined,
                    text: l10n.chatStarterArchiveElectricity,
                  ),
                  (
                    icon: Icons.event_busy_outlined,
                    text: l10n.chatStarterArchiveContracts,
                  ),
                  (
                    icon: Icons.shield_outlined,
                    text: l10n.chatStarterArchiveInsurance,
                  ),
                ],
              ),
            // Sticky top-right actions over the scrolling conversation.
            PositionedDirectional(
              top: statusBarHeight + AppSpacingTokens.xs,
              end: AppSpacingTokens.xs,
              child: Material(
                color: theme.scaffoldBackgroundColor.withValues(
                  alpha: AppOpacityTokens.statusBarScrim,
                ),
                borderRadius: BorderRadius.circular(AppShapeTokens.full),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (unavailable == null)
                      AppIconButton(
                        icon: Icons.tune,
                        tooltip: l10n.filterOpen,
                        onPressed: () => showArchiveChatFilterSheet(context),
                      ),
                    if (unavailable == null && started)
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
              ),
            ),
            // Semi-transparent status bar scrim over scrolling content,
            // matching Overview and Documents.
            if (statusBarHeight > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: statusBarHeight,
                child: IgnorePointer(
                  child: ColoredBox(
                    key: const Key('chat-status-bar-scrim'),
                    color: theme.scaffoldBackgroundColor.withValues(
                      alpha: AppOpacityTokens.statusBarScrim,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
