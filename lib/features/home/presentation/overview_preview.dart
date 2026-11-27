import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../l10n/generated/app_localizations.dart';

/// A recent-activity section of the Overview: a heading with a "See all"
/// button that opens the full list, above the [items], each built by
/// [itemBuilder], as a Material 3 segmented list: every item on a surface
/// of its own, a hairline apart. While they load a spinner stands in their
/// place; when there are none, a note with [emptyText]; when loading
/// them failed, a note with [failedText] and an action to try again
/// through [onRetry].
class OverviewPreview<T> extends StatelessWidget {
  const OverviewPreview({
    super.key,
    required this.title,
    required this.onSeeAll,
    required this.items,
    required this.itemBuilder,
    required this.emptyText,
    required this.failedText,
    required this.onRetry,
  });

  final String title;
  final VoidCallback onSeeAll;
  final AsyncValue<List<T>> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String emptyText;
  final String failedText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                label: l10n.homeSeeAll,
                style: AppButtonStyle.text,
                onPressed: onSeeAll,
              ),
            ],
          ),
        ),
        switch (items) {
          AsyncValue(value: final list?) when list.isEmpty => _Note(emptyText),
          AsyncValue(value: final list?) => AppSegmentedList(
            children: [for (final item in list) itemBuilder(context, item)],
          ),
          AsyncValue(hasError: true) => _Note(
            failedText,
            actionLabel: l10n.tryAgain,
            onAction: onRetry,
          ),
          _ => const Padding(
            padding: EdgeInsets.all(AppSpacingTokens.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }
}

/// A short note in place of a preview's items: nothing there yet, or
/// loading them failed (then with an action to try again).
class _Note extends StatelessWidget {
  const _Note(this.text, {this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: context.ink.muted);
    return AppListSegment(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.md,
          vertical: AppSpacingTokens.sm,
        ),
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
      ),
    );
  }
}
