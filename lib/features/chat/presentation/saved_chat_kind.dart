import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import 'chat_history_controller.dart';

/// How a list shows the past [chat]: an icon for its kind (Document Chat
/// or Archive Chat) and a label naming the kind and the day it last
/// changed.
({IconData icon, String label}) savedChatKind(
  BuildContext context,
  SavedChat chat,
) {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();
  final date = DateFormat.yMMMd(locale).format(chat.updatedAt);
  return switch (chat.key) {
    DocumentChatKey() => (
      icon: Icons.description_outlined,
      label: l10n.chatHistoryDocument(date),
    ),
    ArchiveChatKey() => (
      icon: Icons.forum_outlined,
      label: l10n.chatHistoryArchive(date),
    ),
  };
}
