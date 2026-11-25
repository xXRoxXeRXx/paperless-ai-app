import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'active_filter_chips.dart';
import 'document_filter_sheet.dart';
import 'document_list_controller.dart';

/// Above the Document list: the keyword search field, the filter button
/// and the active filter chips. It changes the list only through
/// `documentQueryProvider`.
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

  void _search(String text) => ref
      .read(documentQueryProvider.notifier)
      .update((q) => q.copyWith(text: text.trim()));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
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
                  hint: l10n.searchHint,
                  clearTooltip: l10n.searchClear,
                  onSubmitted: _search,
                  onCleared: () => _search(''),
                ),
              ),
              AppIconButton(
                icon: Icons.tune,
                tooltip: l10n.filterOpen,
                onPressed: () => showDocumentFilterSheet(context),
              ),
            ],
          ),
        ),
        const ActiveFilterChips(),
      ],
    );
  }
}
