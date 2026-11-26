import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// A recent-activity section of the Overview: a heading with a "See all"
/// button that opens the full list, above [child].
class OverviewPreview extends StatelessWidget {
  const OverviewPreview({
    super.key,
    required this.title,
    required this.onSeeAll,
    required this.child,
  });

  final String title;
  final VoidCallback onSeeAll;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacingTokens.lg,
            bottom: AppSpacingTokens.xs,
          ),
          child: Row(
            children: [
              Expanded(child: Text(title, style: textTheme.titleLarge)),
              AppButton(
                label: AppLocalizations.of(context).homeSeeAll,
                style: AppButtonStyle.text,
                onPressed: onSeeAll,
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

/// A short note in place of a preview's items: nothing there yet, or
/// loading them failed (then with an action to try again).
class OverviewPreviewNote extends StatelessWidget {
  const OverviewPreviewNote(
    this.text, {
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: context.ink.muted);
    return AppCard(
      child: Row(
        children: [
          Expanded(child: Text(text, style: style)),
          if (actionLabel case final label?)
            AppButton(
              label: label,
              style: AppButtonStyle.text,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}
