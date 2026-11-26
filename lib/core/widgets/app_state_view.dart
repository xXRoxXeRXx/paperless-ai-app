import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_button.dart';

/// A centered full-area state: empty, failed or loading. Feature code
/// uses this for every list state instead of building its own.
class AppStateView extends StatelessWidget {
  /// Nothing to show yet, with an [icon] and explanation, and optionally
  /// a [footer] below it, such as suggestions to start with.
  const AppStateView({
    super.key,
    required String this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.footer,
  }) : _loading = false,
       _error = false;

  /// Something failed: [title], the reason in [message], and a retry.
  const AppStateView.error({
    super.key,
    required String this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : icon = Icons.error_outline,
       footer = null,
       _loading = false,
       _error = true;

  /// Loading for the first time.
  const AppStateView.loading({super.key})
    : title = null,
      message = null,
      icon = null,
      actionLabel = null,
      onAction = null,
      footer = null,
      _loading = true,
      _error = false;

  final String? title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? footer;
  final bool _loading;
  final bool _error;

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacingTokens.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null)
              Icon(
                icon,
                size: AppSpacingTokens.xxl,
                color: _error ? colors.error : colors.onSurfaceVariant,
              ),
            const SizedBox(height: AppSpacingTokens.md),
            Text(
              title!,
              style: textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacingTokens.sm),
              Text(
                message!,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacingTokens.lg),
              AppButton(
                label: actionLabel!,
                icon: Icons.refresh,
                style: AppButtonStyle.tonal,
                onPressed: onAction,
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: AppSpacingTokens.lg),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}
