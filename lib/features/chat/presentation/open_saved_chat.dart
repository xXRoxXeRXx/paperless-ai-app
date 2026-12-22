import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../shell/presentation/app_shell.dart';
import 'chat_controller.dart';
import 'chat_history_controller.dart';

/// Continues the past [chat]: a Document Chat opens above its Document,
/// an Archive Chat in the Chat tab, or on its own page to read it where
/// there is no such tab (Paperless-ngx with AI off).
Future<void> openSavedChat(
  BuildContext context,
  WidgetRef ref,
  SavedChat chat,
) async {
  switch (chat.key) {
    case DocumentChatKey(:final documentId):
      context.go(AppRoutes.documentChat(documentId));
    case final ArchiveChatKey key:
      await ref.read(archiveChatProvider.notifier).open(key);
      if (!context.mounted) return;
      if (ref.read(shownShellTabsProvider).contains(ShellTab.chat)) {
        context.go(AppRoutes.archiveChat);
      } else {
        context.push(AppRoutes.savedArchiveChat);
      }
  }
}
