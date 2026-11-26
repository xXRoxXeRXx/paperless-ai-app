import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_detail.dart';
import 'document_detail_controller.dart';
import 'document_list_controller.dart';
import 'document_row.dart';

/// The read-only metadata of one Document in Ink cards: a header card
/// with the title, id, Processing Status and the actions, then the dates
/// and the classification.
class DocumentDetailsView extends ConsumerWidget {
  const DocumentDetailsView({
    super.key,
    required this.documentId,
    required this.detail,
    this.onAskAboutDocument,
    this.onShare,
    this.onOpenInOtherApp,
  });

  final int documentId;
  final AsyncValue<DocumentDetail> detail;

  /// Opens the Document Chat; null hides the action, when the
  /// Capabilities do not allow it.
  final VoidCallback? onAskAboutDocument;

  /// Null disables the action, such as while the file loads.
  final VoidCallback? onShare;

  /// Null disables the action, such as while the file loads.
  final VoidCallback? onOpenInOtherApp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final loaded = detail.value;
    if (loaded == null) {
      if (detail.hasError) {
        return AppStateView.error(
          title: l10n.detailLoadFailed,
          message: errorText(l10n, detail.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(documentDetailProvider(documentId)),
        );
      }
      return const AppStateView.loading();
    }

    final metadata = ref.watch(documentMetadataProvider).value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String? day(DateTime? date) =>
        date == null ? null : DateFormat.yMMMd(locale).format(date);
    final library = loaded.libraryId;
    final correspondent = loaded.correspondentId == null
        ? null
        : metadata?.correspondentName(
            loaded.correspondentId!,
            libraryId: library,
          );
    final type = loaded.documentTypeId == null
        ? null
        : metadata?.documentTypeName(
            loaded.documentTypeId!,
            libraryId: library,
          );
    final tags = [
      for (final id in loaded.tagIds) ?metadata?.tag(id, libraryId: library),
    ];

    final status = loaded.status;

    // A short, fixed set of cards: built at once rather than lazily.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacingTokens.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            tone: AppCardTone.hero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  loaded.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacingTokens.sm),
                Wrap(
                  spacing: AppSpacingTokens.xs,
                  runSpacing: AppSpacingTokens.xs,
                  children: [
                    AppPill(label: '#$documentId', monospace: true),
                    AppPill(
                      label: switch (status) {
                        ProcessingStatus.processed =>
                          l10n.detailStatusProcessed,
                        ProcessingStatus.failed => l10n.detailStatusFailed,
                        ProcessingStatus.skipped => l10n.detailStatusSkipped,
                        null => l10n.detailStatusPending,
                      },
                      tone: switch (status) {
                        ProcessingStatus.processed => AppPillTone.success,
                        ProcessingStatus.failed => AppPillTone.danger,
                        ProcessingStatus.skipped => AppPillTone.warning,
                        null => AppPillTone.neutral,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacingTokens.md),
                if (onAskAboutDocument != null) ...[
                  AppButton(
                    label: l10n.chatAskAboutDocument,
                    icon: Icons.forum_outlined,
                    onPressed: onAskAboutDocument,
                  ),
                  const SizedBox(height: AppSpacingTokens.sm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: l10n.detailShare,
                        icon: Icons.share_outlined,
                        style: AppButtonStyle.outlined,
                        onPressed: onShare,
                      ),
                    ),
                    const SizedBox(width: AppSpacingTokens.sm),
                    Expanded(
                      child: AppButton(
                        label: l10n.detailOpenInOtherApp,
                        icon: Icons.open_in_new,
                        style: AppButtonStyle.outlined,
                        onPressed: onOpenInOtherApp,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacingTokens.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Field(label: l10n.detailCreated, value: day(loaded.created)),
                _Field(label: l10n.detailAdded, value: day(loaded.added)),
                _Field(
                  label: l10n.detailPages,
                  value: loaded.pageCount?.toString(),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacingTokens.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Field(
                  label: l10n.detailCorrespondent,
                  child: correspondent == null
                      ? null
                      : DocumentMetadataPills(correspondent: correspondent),
                ),
                _Field(label: l10n.detailDocumentType, value: type),
                _Field(
                  label: l10n.detailTags,
                  child: tags.isEmpty
                      ? null
                      : DocumentMetadataPills(
                          tags: [for (final tag in tags) (tag.name, tag.color)],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One labelled value; shows a dash when there is none.
class _Field extends StatelessWidget {
  const _Field({required this.label, this.value, this.child});

  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacingTokens.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacingTokens.xs),
          child ?? Text(value ?? '–', style: theme.textTheme.bodyLarge),
        ],
      ),
    );
  }
}
