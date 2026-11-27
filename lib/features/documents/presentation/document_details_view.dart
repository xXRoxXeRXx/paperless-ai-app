import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/app_tag_chip.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document.dart';
import '../data/document_detail.dart';
import 'document_detail_controller.dart';
import 'document_list_controller.dart';

/// The read-only metadata of one Document as Material 3 segmented lists:
/// the actions first, then what the Document is (title, id,
/// classification, tags as chips in their own colours, Library), when it
/// came in, and its Processing Status. Each row names the field with the
/// value below; a missing value shows a dash.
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
    // Empty in Companion Mode and without Libraries: no Library row then.
    final libraries =
        ref.watch(capabilitiesProvider).value?.libraries ?? const [];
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
    final libraryName = [
      for (final l in libraries)
        if (l.id == library) l.name,
    ].firstOrNull;

    final status = loaded.status;

    // A short, fixed set of rows: built at once rather than lazily.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacingTokens.md,
        AppSpacingTokens.sm,
        AppSpacingTokens.md,
        AppSpacingTokens.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Actions(
            onAskAboutDocument: onAskAboutDocument,
            onShare: onShare,
            onOpenInOtherApp: onOpenInOtherApp,
          ),
          const SizedBox(height: AppSpacingTokens.lg),
          AppSegmentedList(
            children: [
              _Field(
                icon: Icons.title,
                label: l10n.detailTitle,
                value: loaded.title,
              ),
              _Field(
                icon: Icons.tag,
                label: l10n.detailDocumentId,
                value: '#$documentId',
                monospace: true,
              ),
              _Field(
                icon: Icons.person_outline,
                label: l10n.detailCorrespondent,
                value: correspondent,
              ),
              _Field(
                icon: Icons.category_outlined,
                label: l10n.detailDocumentType,
                value: type,
              ),
              _Field(
                icon: Icons.label_outline,
                label: l10n.detailTags,
                value: null,
                below: tags.isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(
                          top: AppSpacingTokens.xs,
                        ),
                        child: Wrap(
                          spacing: AppSpacingTokens.sm,
                          runSpacing: AppSpacingTokens.sm,
                          children: [
                            for (final tag in tags)
                              AppTagChip(label: tag.name, color: tag.color),
                          ],
                        ),
                      ),
              ),
              if (libraries.isNotEmpty)
                _Field(
                  icon: Icons.collections_bookmark_outlined,
                  label: l10n.detailLibrary,
                  value: libraryName,
                ),
            ],
          ),
          const SizedBox(height: AppSpacingTokens.lg),
          AppSegmentedList(
            children: [
              _Field(
                icon: Icons.event_outlined,
                label: l10n.detailCreated,
                value: day(loaded.created),
              ),
              _Field(
                icon: Icons.add_circle_outline,
                label: l10n.detailAdded,
                value: day(loaded.added),
              ),
              _Field(
                icon: Icons.auto_stories_outlined,
                label: l10n.detailPages,
                value: loaded.pageCount?.toString(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacingTokens.lg),
          AppSegmentedList(
            children: [
              _Field(
                icon: switch (status) {
                  ProcessingStatus.processed => Icons.check_circle_outline,
                  ProcessingStatus.failed => Icons.error_outline,
                  ProcessingStatus.skipped => Icons.do_not_disturb_on_outlined,
                  null => Icons.hourglass_empty,
                },
                tone: status == ProcessingStatus.failed
                    ? AppIconTone.error
                    : AppIconTone.primary,
                label: l10n.detailProcessingStatus,
                value: switch (status) {
                  ProcessingStatus.processed => l10n.detailStatusProcessed,
                  ProcessingStatus.failed => l10n.detailStatusFailed,
                  ProcessingStatus.skipped => l10n.detailStatusSkipped,
                  null => l10n.detailStatusPending,
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Document's actions as Material 3 buttons: the Document Chat
/// filled, sharing and handing over beside each other, tonal.
class _Actions extends StatelessWidget {
  const _Actions({
    required this.onAskAboutDocument,
    required this.onShare,
    required this.onOpenInOtherApp,
  });

  final VoidCallback? onAskAboutDocument;
  final VoidCallback? onShare;
  final VoidCallback? onOpenInOtherApp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacingTokens.sm,
      children: [
        if (onAskAboutDocument != null)
          AppButton(
            label: l10n.chatAskAboutDocument,
            icon: Icons.forum_outlined,
            onPressed: onAskAboutDocument,
          ),
        Row(
          spacing: AppSpacingTokens.sm,
          children: [
            Expanded(
              child: AppButton(
                label: l10n.detailShare,
                icon: Icons.share_outlined,
                style: AppButtonStyle.tonal,
                onPressed: onShare,
              ),
            ),
            Expanded(
              child: AppButton(
                label: l10n.detailOpenInOtherApp,
                icon: Icons.open_in_new,
                style: AppButtonStyle.tonal,
                onPressed: onOpenInOtherApp,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One field of the details as a list row in a tonal icon: the [label]
/// as the row's title and the [value] below it, a dash when there is
/// none; [below] takes the value's place, such as the tag chips.
class _Field extends StatelessWidget {
  const _Field({
    required this.icon,
    required this.label,
    required this.value,
    this.tone = AppIconTone.primary,
    this.monospace = false,
    this.below,
  });

  final IconData icon;
  final String label;
  final String? value;
  final AppIconTone tone;
  final bool monospace;
  final Widget? below;

  @override
  Widget build(BuildContext context) => AppListItem(
    leadingIcon: icon,
    leadingIconTone: tone,
    title: label,
    subtitle: below == null ? (value ?? '–') : null,
    monospaceSubtitle: monospace,
    below: below,
  );
}
