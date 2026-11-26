import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/lock/app_lock_settings.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_menu_button.dart';
import '../../../../core/widgets/app_switch_list_item.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../app_lock/presentation/app_lock_controller.dart';
import '../settings_section.dart';

/// The app lock: on or off, and the time in the background after which
/// the app locks again. Shown with and without a connection.
class LockSettings extends ConsumerWidget {
  const LockSettings({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final lock = ref.read(appLockControllerProvider.notifier);
    if (!on) return lock.disable();
    final result = await lock.enable(reason: l10n.appLockEnableReason);
    if (result == AppLockEnableResult.noScreenLock) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.appLockNoScreenLock)));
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

    return SettingsSection(
      title: l10n.appLockSectionTitle,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              AppSwitchListItem(
                leadingIcon: Icons.lock_outline,
                title: l10n.appLockSwitch,
                subtitle: lock != null && lock.inactive
                    ? l10n.appLockInactive
                    : l10n.appLockSwitchSubtitle,
                value: settings?.enabled ?? false,
                onChanged: settings == null
                    ? null
                    : (on) => _toggle(context, ref, on),
              ),
              if (settings != null && settings.enabled)
                AppListItem(
                  leadingIcon: Icons.timer_outlined,
                  title: l10n.appLockTimeoutLabel,
                  subtitle: label(settings.timeout),
                  trailing: AppMenuButton<Duration>(
                    icon: Icons.expand_more,
                    tooltip: l10n.appLockTimeoutChange,
                    options: [
                      // A time kept by an earlier version stays pickable.
                      for (final timeout in {
                        ...AppLockSettings.timeouts,
                        settings.timeout,
                      })
                        AppMenuOption(value: timeout, label: label(timeout)),
                    ],
                    selected: settings.timeout,
                    onSelected: ref
                        .read(appLockControllerProvider.notifier)
                        .selectTimeout,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
