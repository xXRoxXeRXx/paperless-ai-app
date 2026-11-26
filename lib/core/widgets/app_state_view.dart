import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'app_brand.dart';
import 'app_button.dart';
import 'app_frame.dart';
import 'app_pill.dart';

/// A centered full-area state in the Ink style: empty, not available,
/// failed or loading. A round mark, a [title], an optional status
/// [badge], the [message] in muted text, an optional retry and an
/// optional [footer]. Feature code uses this for every whole-area state
/// instead of building its own.
class AppStateView extends StatelessWidget {
  /// Nothing to show (yet), or not available: the [icon] framed in a
  /// hairline circle, the explanation in [message], a [badge] such as
  /// "Not available", and optionally a [footer] below.
  const AppStateView({
    super.key,
    required String this.title,
    this.message,
    this.icon,
    this.badge,
    this.actionLabel,
    this.onAction,
    this.footer,
  }) : _kind = _Kind.plain;

  /// A conversation with the Instance's AI waiting to start: the AI mark
  /// in the accent gradient, and optionally a [footer], such as questions
  /// to start with.
  const AppStateView.ai({
    super.key,
    required String this.title,
    this.message,
    this.footer,
  }) : icon = null,
       badge = null,
       actionLabel = null,
       onAction = null,
       _kind = _Kind.ai;

  /// Something failed: [title], the reason in [message], and a retry.
  const AppStateView.error({
    super.key,
    required String this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : icon = Icons.error_outline,
       badge = null,
       footer = null,
       _kind = _Kind.error;

  /// Loading for the first time.
  const AppStateView.loading({super.key})
    : title = null,
      message = null,
      icon = null,
      badge = null,
      actionLabel = null,
      onAction = null,
      footer = null,
      _kind = _Kind.loading;

  final String? title;
  final String? message;
  final IconData? icon;
  final String? badge;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? footer;
  final _Kind _kind;

  static const _mark = AppSpacingTokens.xxl + AppSpacingTokens.md;

  @override
  Widget build(BuildContext context) {
    if (_kind == _Kind.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final ink = context.ink;
    final textTheme = Theme.of(context).textTheme;
    final icon = this.icon;
    final badge = this.badge;
    final message = this.message;
    final actionLabel = this.actionLabel;
    final footer = this.footer;
    final Widget? mark = switch (_kind) {
      _Kind.ai => const AppAiMark(size: _mark),
      _ when icon != null => AppFrame.circle(
        size: _mark,
        borderColor: ink.borderStrong,
        child: Icon(
          icon,
          size: AppSpacingTokens.xl,
          color: _kind == _Kind.error ? ink.danger : ink.muted,
        ),
      ),
      _ => null,
    };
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
              if (mark != null) ...[
                ExcludeSemantics(child: mark),
                const SizedBox(height: AppSpacingTokens.md),
              ],
              Text(
                title!,
                style: textTheme.titleLarge?.copyWith(color: ink.text),
                textAlign: TextAlign.center,
              ),
              if (badge != null) ...[
                const SizedBox(height: AppSpacingTokens.sm),
                AppPill(
                  label: badge,
                  icon: Icons.block,
                  tone: AppPillTone.warning,
                ),
              ],
              if (message != null) ...[
                const SizedBox(height: AppSpacingTokens.sm),
                Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(color: ink.muted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacingTokens.lg),
                AppButton(
                  label: actionLabel,
                  icon: Icons.refresh,
                  style: AppButtonStyle.tonal,
                  onPressed: onAction,
                ),
              ],
              if (footer != null) ...[
                const SizedBox(height: AppSpacingTokens.lg),
                footer,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _Kind { plain, ai, error, loading }
