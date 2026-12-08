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
    final (hint, unlockIcon) = switch (method) {
      UnlockMethod.biometrics => (
        l10n.appLockBiometricsHint,
        Icons.fingerprint,
      ),
      UnlockMethod.deviceCredential || UnlockMethod.none => (
        l10n.appLockDeviceCredentialHint,
        Icons.pin_outlined,
      ),
    };
    return Scaffold(
      key: const Key('appLock.screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacingTokens.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: AppSizeTokens.stateIcon),
                const SizedBox(height: AppSpacingTokens.md),
                Text(
                  l10n.appLockLockedTitle,
                  style: textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacingTokens.sm),
                Text(
                  hint,
                  style: textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacingTokens.lg),
                AppButton(
                  label: l10n.appLockUnlock,
                  icon: unlockIcon,
                  onPressed: () => ref
                      .read(appLockControllerProvider.notifier)
                      .unlock(
                        authPrompt(l10n, reason: l10n.appLockUnlockReason),
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
