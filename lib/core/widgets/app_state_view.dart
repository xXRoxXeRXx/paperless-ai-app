import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_button.dart';

/// A centred whole-area state in the native Material 3 look: empty, not
/// available, failed or loading. A plain icon, a [title] in
/// `headlineSmall`, an optional [badge] and the [message] in muted
/// `bodyMedium`, and an optional action as a Material button. Feature code
/// uses this for every whole-area state instead of building its own.
class AppStateView extends StatelessWidget {
  /// Nothing to show (yet), or not available: the [icon] in
  /// `onSurfaceVariant`, the explanation in [message], a [badge] such as
  /// "Not available" as a short label under the title.
  const AppStateView({
    super.key,
    required String this.title,
    this.message,
    this.icon,
    this.badge,
    this.actionLabel,
    this.onAction,
  }) : _kind = _Kind.plain;

  /// Something failed: an icon in `error`, the [title], the reason in
  /// [message], and a retry.
  const AppStateView.error({
    super.key,
    required String this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : icon = Icons.error_outline,
       badge = null,
       _kind = _Kind.error;

  /// Loading for the first time: a centred progress indicator.
  const AppStateView.loading({super.key})
    : title = null,
      message = null,
      icon = null,
      badge = null,
      actionLabel = null,
      onAction = null,
      _kind = _Kind.loading;

  final String? title;
  final String? message;
  final IconData? icon;
  final String? badge;
  final String? actionLabel;
  final VoidCallback? onAction;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    if (_kind == _Kind.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final muted = colors.onSurfaceVariant;
    final icon = this.icon;
    final badge = this.badge;
    final message = this.message;
    final actionLabel = this.actionLabel;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacingTokens.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.readingWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                ExcludeSemantics(
                  child: Icon(
                    icon,
                    size: AppSizeTokens.stateIcon,
                    color: _kind == _Kind.error ? colors.error : muted,
                  ),
                ),
                const SizedBox(height: AppSpacingTokens.md),
              ],
              Text(
                title!,
                style: textTheme.headlineSmall?.copyWith(
                  color: colors.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              if (badge != null) ...[
                const SizedBox(height: AppSpacingTokens.xs),
                Text(
                  badge,
                  style: textTheme.labelLarge?.copyWith(color: muted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (message != null) ...[
                const SizedBox(height: AppSpacingTokens.sm),
                Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(color: muted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacingTokens.lg),
                AppButton(
                  label: actionLabel,
                  icon: _kind == _Kind.error ? Icons.refresh : null,
                  style: AppButtonStyle.tonal,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _Kind { plain, error, loading }
