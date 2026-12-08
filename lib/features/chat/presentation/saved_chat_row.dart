import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_list_item.dart';
import 'chat_history_controller.dart';
import 'saved_chat_kind.dart';

/// One past chat row: a tonal icon for its kind, its first question, its kind
/// and when it last changed, with a trailing chevron.
class SavedChatRow extends StatelessWidget {
  const SavedChatRow({super.key, required this.chat, required this.onTap});

  final SavedChat chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:icon, :tone, :label) = savedChatKind(context, chat);
    return AppListItem(
      leading: AppListLeading.tonalIcon(icon, tone: tone),
      title: chat.title,
      subtitle: label,
      titleMaxLines: 1,
      subtitleMaxLines: 1,
      trailing: const AppListTrailing.icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
