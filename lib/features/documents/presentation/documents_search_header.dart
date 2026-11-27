import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'active_filter_chips.dart';
import 'document_filter_sheet.dart';
import 'document_list_controller.dart';
import 'semantic_search_controller.dart';

/// Above the Document list: the search field, the keyword/semantic toggle
/// (only when the Capabilities allow the semantic search), the filter
/// button and the active filter chips. Keyword search changes the list
/// through `documentQueryProvider`; semantic search sets
/// `semanticQueryProvider`. Filters do not apply to the semantic search,
/// so their controls are hidden in that mode. In semantic mode the header
/// glows in the accent, the toggle is filled and an "AI search" pill marks
/// the mode.
class DocumentsSearchHeader extends ConsumerStatefulWidget {
  const DocumentsSearchHeader({super.key});

  @override
  ConsumerState<DocumentsSearchHeader> createState() =>
      _DocumentsSearchHeaderState();
}

class _DocumentsSearchHeaderState extends ConsumerState<DocumentsSearchHeader> {
  late final TextEditingController _text = TextEditingController(
    text: ref.read(documentQueryProvider).text,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String text) {
    if (ref.read(searchModeProvider) == SearchMode.semantic) {
      ref.read(semanticQueryProvider.notifier).set(text);
    } else {
      ref
          .read(documentQueryProvider.notifier)
          .update((q) => q.copyWith(text: text.trim()));
    }
  }

  /// Switches the mode and searches the words already typed in the new one.
  void _toggleMode() {
    toggleSearchMode(ref);
    if (_text.text.trim().isNotEmpty) _search(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    // Words searched from elsewhere, like the Overview, show here too.
    ref.listen(documentQueryProvider.select((q) => q.text), (_, text) {
      if (ref.read(searchModeProvider) == SearchMode.keyword &&
          _text.text.trim() != text) {
        _text.text = text;
      }
    });
    final l10n = AppLocalizations.of(context);
    final semanticAvailable = ref.watch(semanticSearchAvailableProvider);
    final semantic = ref.watch(searchModeProvider) == SearchMode.semantic;
    final ink = context.ink;
    final motion = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : motion.motionMedium,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: semantic ? ink.heroGradient : null,
        border: Border(
          bottom: BorderSide(
            color: semantic ? ink.accent : Colors.transparent,
            width: AppSizeTokens.hairline,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacingTokens.md,
              AppSpacingTokens.sm,
              AppSpacingTokens.sm,
              AppSpacingTokens.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: AppSearchField(
                    controller: _text,
                    hint: semantic ? l10n.semanticHint : l10n.searchHint,
                    clearTooltip: l10n.searchClear,
                    onSubmitted: _search,
                    onCleared: () => _search(''),
                  ),
                ),
                if (semanticAvailable)
                  semantic
                      ? AppIconButton.filled(
                          icon: Icons.auto_awesome,
                          tooltip: l10n.semanticToggleOff,
                          onPressed: _toggleMode,
                        )
                      : AppIconButton(
                          icon: Icons.auto_awesome_outlined,
                          tooltip: l10n.semanticToggleOn,
                          onPressed: _toggleMode,
                        ),
                if (!semantic)
                  AppIconButton(
                    icon: Icons.tune,
                    tooltip: l10n.filterOpen,
                    onPressed: () => showDocumentFilterSheet(context),
                  ),
              ],
            ),
          ),
          if (semantic)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacingTokens.md,
                0,
                AppSpacingTokens.md,
                AppSpacingTokens.sm,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppPill(
                  label: l10n.semanticModeIndicator,
                  icon: Icons.auto_awesome,
                  tone: AppPillTone.accent,
                ),
              ),
            )
          else
            const ActiveFilterChips(),
        ],
      ),
    );
  }
}
