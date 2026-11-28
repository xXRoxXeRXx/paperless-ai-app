import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_menu_button.dart';
import '../../../core/widgets/app_menu_chip.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_list_controller.dart';

/// Picks one Library or all readable ones above the Document list.
///
/// Shown only when the Capabilities say the Instance has Libraries, so
/// Companion Mode gets no Library controls. It offers only the Libraries
/// the key may read and changes the list (and the keyword search, which
/// shares the query) through `documentQueryProvider` (`libraryId`). A
/// change of Library drops the tag, correspondent and type filters, whose
/// ids are only unique within one Library.
class LibraryScopeBar extends ConsumerWidget {
  const LibraryScopeBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).value;
    if (caps == null || !caps.hasLibraries || caps.libraries.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(
      documentQueryProvider.select((q) => q.libraryId),
    );
    return Padding(
      // As much room below the chip as the search header leaves above it.
      padding: const EdgeInsets.fromLTRB(
        AppSpacingTokens.md,
        0,
        AppSpacingTokens.md,
        AppSpacingTokens.sm,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppMenuChip<int?>(
          icon: Icons.folder_copy_outlined,
          tooltip: l10n.libraryFilterTooltip,
          selected: selected,
          onSelected: (id) => ref
              .read(documentQueryProvider.notifier)
              .update((q) => q.inLibrary(id)),
          options: [
            AppMenuOption(value: null, label: l10n.libraryFilterAll),
            for (final library in caps.libraries)
              AppMenuOption(value: library.id, label: library.name),
          ],
        ),
      ),
    );
  }
}

/// In semantic mode, in place of [LibraryScopeBar]: says that the search
/// covers every readable Library, since the Instance cannot limit it to
/// one. Shown only when the Instance has Libraries.
class SemanticLibraryNote extends ConsumerWidget {
  const SemanticLibraryNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider).value;
    if (caps == null || !caps.hasLibraries || caps.libraries.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingTokens.md,
        vertical: AppSpacingTokens.xs,
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: AppSizeTokens.iconSmall, color: color),
          const SizedBox(width: AppSpacingTokens.sm),
          Expanded(
            child: Text(
              AppLocalizations.of(context).semanticAllLibraries,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
