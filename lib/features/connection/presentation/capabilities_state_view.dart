import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shows [builder] with the current [Capabilities], a progress note while
/// they are detected for the first time, or the failure with a "check
/// again" action. Shows nothing while disconnected.
class CapabilitiesStateView extends ConsumerWidget {
  const CapabilitiesStateView({super.key, required this.builder});

  final Widget Function(BuildContext context, Capabilities capabilities)
  builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(capabilitiesProvider);

    if (state.hasError && !state.isLoading) {
      final error = state.error;
      return _Failure(
        message: error is InstanceError
            ? instanceErrorText(l10n, error)
            : l10n.errorUnexpected,
        onRetry: () => ref.read(capabilitiesProvider.notifier).recheck(),
      );
    }
    final capabilities = state.value;
    if (capabilities != null) return builder(context, capabilities);
    if (!state.isLoading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.lg),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: AppSpacingTokens.lg,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacingTokens.md),
          Expanded(child: Text(l10n.homeCapabilitiesChecking)),
        ],
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppCard(
      tone: AppCardTone.error,
      // Builder: the text styles come from the card's recolored theme.
      child: Builder(
        builder: (context) {
          final textTheme = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.capabilitiesCheckFailed, style: textTheme.titleMedium),
              const SizedBox(height: AppSpacingTokens.sm),
              Text(message, style: textTheme.bodyMedium),
              const SizedBox(height: AppSpacingTokens.md),
              AppButton(
                label: l10n.capabilitiesCheckAgain,
                icon: Icons.refresh,
                style: AppButtonStyle.tonal,
                onPressed: onRetry,
              ),
            ],
          );
        },
      ),
    );
  }
}
