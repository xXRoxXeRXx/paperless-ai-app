import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Why a chat with [access] cannot be used; null when it can, and while
/// the Capabilities are not known yet.
String? chatUnavailableReason(AppLocalizations l10n, Access? access) =>
    access == null
    ? null
    : unavailableReasonText(
        l10n,
        access,
        missingPermission: l10n.accessChatMissingPermission,
        disabledOnInstance: l10n.accessChatDisabled,
      );

/// Shown in place of a conversation that cannot be used, with the
/// [reason] from [chatUnavailableReason].
class ChatUnavailableView extends StatelessWidget {
  const ChatUnavailableView({
    super.key,
    required this.title,
    required this.reason,
  });

  final String title;
  final String reason;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: AppStateView(
      icon: Icons.forum_outlined,
      title: title,
      badge: AppLocalizations.of(context).chatUnavailableBadge,
      message: reason,
    ),
  );
}
