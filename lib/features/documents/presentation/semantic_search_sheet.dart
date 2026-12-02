import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_selection.dart';
import 'library_scope_bar.dart';
import 'semantic_results_view.dart';
import 'semantic_search_controller.dart';

/// Opens the semantic (RAG) search in a bottom sheet.
///
/// When [initialQuery] is non-empty, that query is adopted and searched
/// immediately; otherwise the last semantic search of the session stays.
Future<void> showSemanticSearchSheet(
  BuildContext context, {
  String? initialQuery,
}) => showAppBottomSheet(
  context,
  builder: (context, scroll) =>
      SemanticSearchSheet(scroll: scroll, initialQuery: initialQuery),
);

/// Semantic (RAG) search inside a bottom sheet: its own search field, the
/// all-Libraries note when Libraries exist, and the ranked results list.
/// Tapping a result closes the sheet and opens the Document.
class SemanticSearchSheet extends ConsumerStatefulWidget {
  const SemanticSearchSheet({super.key, this.scroll, this.initialQuery});

  final ScrollController? scroll;
  final String? initialQuery;

  @override
  ConsumerState<SemanticSearchSheet> createState() =>
      _SemanticSearchSheetState();
}

class _SemanticSearchSheetState extends ConsumerState<SemanticSearchSheet> {
  late final TextEditingController _text;
  late final bool _autoFocus;

  @override
  void initState() {
    super.initState();
    final incoming = widget.initialQuery?.trim() ?? '';
    final existing = ref.read(semanticQueryProvider);
    final seed = incoming.isNotEmpty ? incoming : existing;
    _text = TextEditingController(text: seed);
    _autoFocus = seed.isEmpty;
    if (incoming.isNotEmpty && incoming != existing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(semanticQueryProvider.notifier).set(incoming);
        }
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _search(String text) =>
      ref.read(semanticQueryProvider.notifier).set(text);

  @override
  Widget build(BuildContext context) {
    // A Recent Search picked below shows in the field.
    ref.listen(semanticQueryProvider, (_, text) {
      if (_text.text.trim() != text) _text.text = text;
    });
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacingTokens.md,
            0,
            AppSpacingTokens.md,
            AppSpacingTokens.sm,
          ),
          child: AppSearchField(
            controller: _text,
            hint: l10n.semanticHint,
            clearTooltip: l10n.searchClear,
            autoFocus: _autoFocus,
            onSubmitted: _search,
            onCleared: () => _search(''),
          ),
        ),
        const SemanticLibraryNote(),
        Expanded(
          child: SemanticResultsView(
            scroll: widget.scroll,
            onDocumentTap: (id) {
              Navigator.of(context).pop();
              ref.read(documentSelectionProvider.notifier).open(id);
            },
          ),
        ),
      ],
    );
  }
}
