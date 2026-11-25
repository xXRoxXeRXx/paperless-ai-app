import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_detail.dart';
import 'document_detail_controller.dart';
import 'document_list_controller.dart';

/// The read-only metadata of one Document.
class DocumentDetailsView extends ConsumerWidget {
  const DocumentDetailsView({
    super.key,
    required this.documentId,
    required this.detail,
  });

  final int documentId;
  final AsyncValue<DocumentDetail> detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final loaded = detail.value;
    if (loaded == null) {
      if (detail.hasError) {
        final error = detail.error;
        return AppStateView.error(
          title: l10n.detailLoadFailed,
          message: error is InstanceError
              ? instanceErrorText(l10n, error)
              : l10n.errorUnexpected,
          actionLabel: l10n.documentsTryAgain,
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
        : metadata?.documentTypeName(loaded.documentTypeId!, libraryId: library);
    final tags = [
      for (final id in loaded.tagIds) ?metadata?.tag(id, libraryId: library),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSpacingTokens.md),
      children: [
        Text(loaded.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacingTokens.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Field(label: l10n.detailCreated, value: day(loaded.created)),
              _Field(label: l10n.detailAdded, value: day(loaded.added)),
              _Field(label: l10n.detailCorrespondent, value: correspondent),
              _Field(label: l10n.detailDocumentType, value: type),
              _Field(
                label: l10n.detailTags,
                child: tags.isEmpty
                    ? null
                    : Wrap(
                        spacing: AppSpacingTokens.sm,
                        runSpacing: AppSpacingTokens.xs,
                        children: [
                          for (final tag in tags)
                            _TagLabel(name: tag.name, color: tag.color),
                        ],
                      ),
              ),
              _Field(
                label: l10n.detailPages,
                value: loaded.pageCount?.toString(),
              ),
              _Field(
                label: l10n.detailProcessingStatus,
                value: switch (loaded.status) {
                  ProcessingStatus.processed => l10n.detailStatusProcessed,
                  ProcessingStatus.failed => l10n.detailStatusFailed,
                  ProcessingStatus.skipped => l10n.detailStatusSkipped,
                  null => l10n.detailStatusPending,
                },
              ),
            ],
          ),
        ),
      ],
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

/// A tag name with a dot in the tag's color.
class _TagLabel extends StatelessWidget {
  const _TagLabel({required this.name, this.color});

  final String name;
  final String? color;

  static Color? _parse(String? css) {
    final hex = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(css ?? '');
    if (hex == null) return null;
    return Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.circle,
          size: AppSpacingTokens.sm + AppSpacingTokens.xs,
          color: _parse(color) ?? theme.colorScheme.primary,
        ),
        const SizedBox(width: AppSpacingTokens.xs),
        Text(name, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}
