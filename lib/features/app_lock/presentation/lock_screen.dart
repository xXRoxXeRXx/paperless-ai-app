import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/lock/device_authenticator.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'app_lock_controller.dart';

/// Covers the app while it is locked and offers to unlock it.
class LockScreen extends ConsumerWidget {
  const LockScreen({super.key, required this.method});

  /// What the device unlocks with; picks the hint.
  final UnlockMethod method;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      key: const Key('appLock.screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacingTokens.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: AppSpacingTokens.xxl),
                const SizedBox(height: AppSpacingTokens.md),
                Text(
                  l10n.appLockLockedTitle,
                  style: textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacingTokens.sm),
                Text(
                  method == UnlockMethod.biometrics
                      ? l10n.appLockBiometricsHint
                      : l10n.appLockDeviceCredentialHint,
                  style: textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacingTokens.lg),
                AppButton(
                  label: l10n.appLockUnlock,
                  icon: method == UnlockMethod.biometrics
                      ? Icons.fingerprint
                      : Icons.pin_outlined,
                  onPressed: () => ref
                      .read(appLockControllerProvider.notifier)
                      .unlock(reason: l10n.appLockUnlockReason),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
