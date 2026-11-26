import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_frame.dart';
import '../../../core/widgets/app_pill.dart';

/// A whole-area state of a chat in the Ink style: a round mark, a
/// [title], an optional status [badge], the [message] and an optional
/// [footer], such as questions to start with.
///
/// An [available] chat wears the Paperless-AI mark in the accent
/// gradient; one that cannot be used a quiet framed [icon] instead.
class ChatStateView extends StatelessWidget {
  const ChatStateView({
    super.key,
    required this.title,
    required this.message,
    this.available = true,
    this.icon = Icons.auto_awesome,
    this.badge,
    this.footer,
  });

  final String title;
  final String message;
  final bool available;
  final IconData icon;
  final String? badge;
  final Widget? footer;

  static const _mark = AppSpacingTokens.xxl + AppSpacingTokens.md;

  @override
  Widget build(BuildContext context) {
    final ink = context.ink;
    final textTheme = Theme.of(context).textTheme;
    final badge = this.badge;
    final footer = this.footer;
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
              ExcludeSemantics(
                child: available
                    ? Container(
                        width: _mark,
                        height: _mark,
                        decoration: BoxDecoration(
                          gradient: ink.accentGradient,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: AppSpacingTokens.xl,
                          color: ink.onAccent,
                        ),
                      )
                    : AppFrame.circle(
                        size: _mark,
                        borderColor: ink.borderStrong,
                        child: Icon(
                          icon,
                          size: AppSpacingTokens.xl,
                          color: ink.muted,
                        ),
                      ),
              ),
              const SizedBox(height: AppSpacingTokens.md),
              Text(
                title,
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
              const SizedBox(height: AppSpacingTokens.sm),
              Text(
                message,
                style: textTheme.bodyMedium?.copyWith(color: ink.muted),
                textAlign: TextAlign.center,
              ),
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
