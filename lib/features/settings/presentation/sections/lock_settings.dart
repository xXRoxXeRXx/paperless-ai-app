import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/lock/app_lock_settings.dart';
import '../../../../core/widgets/app_choice_list_item.dart';
import '../../../../core/widgets/app_confirm_dialog.dart';
import '../../../../core/widgets/app_list_group.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/app_switch_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../app_lock/presentation/app_lock_controller.dart';
import '../../../file_locations/data/file_locations.dart';

/// The app lock: on or off, and the time in the background after which
/// the app locks again. Shown with and without a connection.
class LockSettings extends ConsumerWidget {
  const LockSettings({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final lock = ref.read(appLockControllerProvider.notifier);
    if (!on) {
      return lock.disable(authPrompt(l10n, reason: l10n.appLockDisableReason));
    }
    // The lock takes the locations of every Account in the Files app away,
    // and with them what was saved there and is not sent yet.
    final waiting = await ref.read(fileLocationsWaitingProvider)(
      everyAccount: true,
    );
    if (waiting > 0) {
      if (!context.mounted) return;
      final confirmed = await showAppConfirmDialog(
        context,
        title: l10n.appLockSwitch,
        body: l10n.fileLocationsWaiting(waiting),
        confirmLabel: l10n.appLockSwitch,
      );
      if (!confirmed) return;
    }
    final result = await lock.enable(
      authPrompt(l10n, reason: l10n.appLockEnableReason),
    );
    if (result == AppLockEnableResult.noScreenLock) {
      showAppSnackBar(messenger, l10n.appLockNoScreenLock);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lock = ref.watch(appLockControllerProvider).value;
    final settings = lock?.settings;
    String label(Duration timeout) => timeout == Duration.zero
        ? l10n.appLockTimeoutImmediately
        : l10n.appLockTimeoutMinutes(timeout.inMinutes);

    return AppListGroup(
      children: [
        AppSwitchListItem(
          leadingIcon: Icons.lock_outline,
          leadingIconTone: AppIconTone.tertiary,
          title: l10n.appLockSwitch,
          subtitle: lock != null && lock.inactive
              ? l10n.appLockInactive
              : [
                  l10n.appLockSwitchSubtitle,
                  if (ref.watch(fileLocationsProvider).isSupported)
                    l10n.fileLocationsLockHint,
                ].join(' '),
          value: settings?.enabled ?? false,
          onChanged: settings == null
              ? null
              : (on) => _toggle(context, ref, on),
        ),
        if (settings != null && settings.enabled)
          AppChoiceListItem<Duration>(
            leadingIcon: Icons.timer_outlined,
            leadingIconTone: AppIconTone.tertiary,
            title: l10n.appLockTimeoutLabel,
            tooltip: l10n.appLockTimeoutChange,
            choices: AppLockSettings.timeouts,
            label: label,
            value: settings.timeout,
            onSelected: ref
                .read(appLockControllerProvider.notifier)
                .selectTimeout,
          ),
      ],
    );
  }
}
