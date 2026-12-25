import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/connection/user_avatar_provider.dart';
import '../../../core/credentials/account.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_group.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The Accounts on the device, opened from the user avatar on the
/// Overview, as an account switcher: the active Account first (selected,
/// opens its Instance details), then the others (choosing one switches to
/// it and returns to the Overview), and adding another Account.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(connectionControllerProvider).value;
    final active = status is Connected ? status.account : null;
    final others = status is Connected
        ? [
            for (final a in status.accounts)
              if (a.id != active?.id) a,
          ]
        : const <Account>[];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountsTitle)),
      body: SafeArea(
        child: ListView(
          padding: listPagePadding.copyWith(top: AppSpacingTokens.sm),
          children: [
            AppListGroup(
              selectedIndex: active != null ? 0 : null,
              children: [
                if (active != null) _ActiveAccountRow(account: active),
                for (final account in others) _AccountRow(account: account),
                AppListItem(
                  leading: const AppListLeading.tonalIcon(
                    Icons.person_add_alt_1_outlined,
                    tone: AppIconTone.secondary,
                  ),
                  title: l10n.accountsAdd,
                  onTap: () => context.push(AppRoutes.addAccount),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The active Account with the user and picture as the Instance reports
/// them now; opens its Instance details.
class _ActiveAccountRow extends ConsumerWidget {
  const _ActiveAccountRow({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final caps = ref.watch(capabilitiesProvider).current;
    final userName = caps?.userName ?? account.userName;
    return AppListItem(
      selected: true,
      overline: instanceKindText(
        l10n,
        account.credentials.instanceType,
        archiveMode: caps?.archiveMode,
      ),
      leading: const AppListLeading.widget(
        UserAvatarCircle(size: AppSizeTokens.tonalIcon),
      ),
      title: userName ?? l10n.connectionInstance,
      subtitle: account.credentials.url.toString(),
      titleMaxLines: 1,
      subtitleMaxLines: 1,
      trailing: const AppListTrailing.icon(Icons.chevron_right),
      onTap: () => context.push(AppRoutes.instance),
    );
  }
}

/// Another Account, named as last seen; choosing it switches to it.
class _AccountRow extends ConsumerWidget {
  const _AccountRow({required this.account});

  final Account account;

  Future<void> _switch(BuildContext context, WidgetRef ref) async {
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // A message shown until now is about the Account left. Cleared the
    // moment the Account changes, not afterwards: work cut off by the switch
    // may show its message right then.
    final subscription = ref.listenManual(connectionControllerProvider, (
      previous,
      next,
    ) {
      if (_activeId(previous?.value) != _activeId(next.value)) {
        clearAppSnackBars(messenger);
      }
    });
    try {
      await ref
          .read(connectionControllerProvider.notifier)
          .switchAccount(account.id);
    } finally {
      subscription.close();
    }
    router.go(AppRoutes.home);
  }

  static String? _activeId(ConnectionStatus? status) =>
      status is Connected ? status.account.id : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final avatarBytes = ref
        .watch(cachedAccountAvatarProvider(account.id))
        .value;
    return AppListItem(
      leading: AppListLeading.widget(
        AccountAvatarCircle(
          name: account.userName,
          bytes: avatarBytes,
          size: AppSizeTokens.tonalIcon,
        ),
      ),
      overline: instanceTypeText(l10n, account.credentials.instanceType),
      title: account.userName ?? l10n.connectionInstance,
      subtitle: account.credentials.url.toString(),
      titleMaxLines: 1,
      subtitleMaxLines: 1,
      onTap: () => _switch(context, ref),
    );
  }
}
