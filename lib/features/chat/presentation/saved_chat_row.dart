import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'chat_history_controller.dart';
import 'saved_chat_kind.dart';

/// One past chat row: a tonal icon for its kind, its first question, its kind
/// and when it last changed. With [onDelete] it ends in an action menu
/// offering Delete chat; otherwise in a chevron.
class SavedChatRow extends StatelessWidget {
  const SavedChatRow({
    super.key,
    required this.chat,
    required this.onTap,
    this.onDelete,
  });

  final SavedChat chat;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:icon, :tone, :label) = savedChatKind(context, chat);
    final onDelete = this.onDelete;
    return AppListItem(
      leading: AppListLeading.tonalIcon(icon, tone: tone),
      title: chat.title,
      subtitle: label,
      titleMaxLines: 1,
      subtitleMaxLines: 1,
      trailing: onDelete == null
          ? const AppListTrailing.icon(Icons.chevron_right)
          : AppListTrailing.widget(
              AppActionMenuButton<_SavedChatAction>(
                tooltip: l10n.chatActions,
                options: [
                  AppMenuOption(
                    value: _SavedChatAction.delete,
                    label: l10n.chatDelete,
                    icon: Icons.delete_outline,
                  ),
                ],
                onSelected: (action) => switch (action) {
                  _SavedChatAction.delete => onDelete(),
                },
              ),
            ),
      onTap: onTap,
    );
  }
}

enum _SavedChatAction { delete }
