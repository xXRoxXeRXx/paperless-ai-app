import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'document_list_controller.dart';
import 'semantic_search_controller.dart';
import 'semantic_search_sheet.dart';

/// The keyword search field in the Documents app bar, with an inline button
/// to open the semantic (RAG) search sheet when the Capabilities allow it.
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

  void _search(String text) => searchDocumentsFor(ref, text);

  @override
  Widget build(BuildContext context) {
    // Words searched from elsewhere (searchDocumentsFor, e.g. from the
    // Overview) show here too.
    ref.listen(documentQueryProvider.select((q) => q.text), (_, text) {
      if (_text.text.trim() != text) {
        _text.text = text;
      }
    });
    final l10n = AppLocalizations.of(context);
    final semanticAvailable = ref.watch(semanticSearchAvailableProvider);
    return AppSearchField(
      controller: _text,
      hint: l10n.searchHint,
      clearTooltip: l10n.searchClear,
      onSubmitted: _search,
      onCleared: () => _search(''),
      // Same container colour as the Overview search bar.
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      trailing: [
        if (semanticAvailable)
          AppIconButton(
            icon: Icons.auto_awesome_outlined,
            tooltip: l10n.semanticToggleOn,
            onPressed: () =>
                showSemanticSearchSheet(context, initialQuery: _text.text),
          ),
      ],
    );
  }
}
