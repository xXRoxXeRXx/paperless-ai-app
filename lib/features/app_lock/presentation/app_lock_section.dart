import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/lock/app_lock_settings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_segmented_choice.dart';
import '../../../core/widgets/app_switch_list_item.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'app_lock_controller.dart';

/// The app lock settings: on or off, and the time in the background after
/// which the app locks again. Self-contained, so any settings screen can
/// host it.
class AppLockSection extends ConsumerWidget {
  const AppLockSection({super.key});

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
    final settings = ref.watch(appLockControllerProvider).value?.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.appLockSectionTitle,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        AppCard(
          padded: false,
          child: AppSwitchListItem(
            leadingIcon: Icons.lock_outline,
            title: l10n.appLockSwitch,
            subtitle: l10n.appLockSwitchSubtitle,
            value: settings?.enabled ?? false,
            onChanged: settings == null
                ? null
                : (on) => _toggle(context, ref, on),
          ),
        ),
        if (settings?.enabled ?? false) ...[
          const SizedBox(height: AppSpacingTokens.md),
          Text(l10n.appLockTimeoutLabel),
          const SizedBox(height: AppSpacingTokens.sm),
          AppSegmentedChoice<Duration>(
            options: [
              for (final timeout in AppLockSettings.timeouts)
                AppChoiceOption(
                  value: timeout,
                  label: timeout == Duration.zero
                      ? l10n.appLockTimeoutImmediately
                      : l10n.appLockTimeoutMinutes(timeout.inMinutes),
                ),
            ],
            selected: settings!.timeout,
            onChanged: ref
                .read(appLockControllerProvider.notifier)
                .selectTimeout,
          ),
        ],
      ],
    );
  }
}
