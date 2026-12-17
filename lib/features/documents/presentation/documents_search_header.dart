import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../shell/presentation/app_shell.dart';
import 'document_list_controller.dart';
import 'saved_views_controller.dart';
import 'semantic_search_controller.dart';
import 'semantic_search_sheet.dart';

/// Asks the keyword search field of the Documents to take the keyboard
/// focus the next time it shows, once (the Search Documents Shortcut).
class DocumentsSearchFocusRequest extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  void _consume() => state = false;
}

final documentsSearchFocusRequestProvider =
    NotifierProvider<DocumentsSearchFocusRequest, bool>(
      DocumentsSearchFocusRequest.new,
    );

/// What the keyword search field of the Documents holds while it has the
/// keyboard focus, so the list can offer matching keyword Recent Searches;
/// null while the field does not have the focus.
class DocumentsSearchDraft extends Notifier<String?> {
  @override
  String? build() => null;

  /// The Recent Search picked last, until the field shows it.
  String? _picked;

  void _edit(String? text) => state = text;

  void _pick(String query) {
    _picked = query;
    state = null;
  }

  String? _takePicked() {
    final picked = _picked;
    _picked = null;
    return picked;
  }
}

final documentsSearchDraftProvider =
    NotifierProvider<DocumentsSearchDraft, String?>(DocumentsSearchDraft.new);

/// Searches the Documents for the keyword Recent Search [query] picked
/// below the focused search field: the field shows it and lets go of the
/// keyboard.
void searchRecentKeywords(WidgetRef ref, String query) {
  searchDocumentsFor(ref, query);
  ref.read(documentsSearchDraftProvider.notifier)._pick(query);
}

/// The keyword search bar row in the Documents app bar, with the menu button
/// outside its leading edge (when enabled) and a trailing button outside its
/// trailing edge to open the semantic (RAG) search sheet when the Capabilities
/// allow it.
class DocumentsSearchHeader extends ConsumerStatefulWidget {
  const DocumentsSearchHeader({super.key, this.showMenuButton = true});

  /// Whether to replace the leading search icon with the shell's modal
  /// navigation rail menu button (suppressed when a back button already sits
  /// beside the search bar).
  final bool showMenuButton;

  @override
  ConsumerState<DocumentsSearchHeader> createState() =>
      _DocumentsSearchHeaderState();
}

class _DocumentsSearchHeaderState extends ConsumerState<DocumentsSearchHeader> {
  late final TextEditingController _text = TextEditingController(
    text: ref.read(openSavedViewProvider) == null
        ? ref.read(documentQueryProvider).text
        : '',
  );

  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_publishDraft);
    _text.addListener(_publishDraft);
    // A field built afresh has no focus, whatever an earlier one had.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishDraft();
    });
    if (ref.read(documentsSearchFocusRequestProvider)) _takeFocus();
  }

  /// Whether a picked Recent Search is letting go of the focus, so the
  /// words it puts in the field offer no Recent Searches meanwhile.
  bool _lettingGo = false;

  void _publishDraft() {
    if (!_focus.hasFocus) _lettingGo = false;
    ref
        .read(documentsSearchDraftProvider.notifier)
        ._edit(_focus.hasFocus && !_lettingGo ? _text.text : null);
  }

  /// Focuses the field once it shows, which opens the keyboard.
  void _takeFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(documentsSearchFocusRequestProvider.notifier)._consume();
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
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
    // An open Saved View is not searched: the field shows no words while
    // it is open, and the earlier ones again once it is left. Searching
    // leaves the view.
    ref.listen(openSavedViewProvider, (_, view) {
      _text.text = view == null ? ref.read(documentQueryProvider).text : '';
    });
    ref.listen(documentsSearchDraftProvider, (_, _) {
      final picked = ref
          .read(documentsSearchDraftProvider.notifier)
          ._takePicked();
      if (picked == null) return;
      _lettingGo = true;
      _text.text = picked;
      _focus.unfocus();
    });
    ref.listen(documentsSearchFocusRequestProvider, (_, requested) {
      if (requested) _takeFocus();
    });
    final l10n = AppLocalizations.of(context);
    final semanticAvailable = ref.watch(semanticSearchAvailableProvider);
    final showMenu =
        widget.showMenuButton && AppShellMenu.maybeOpen(context) != null;
    return Row(
      children: [
        if (showMenu) ...[
          const AppShellMenuButton(),
          const SizedBox(width: AppSpacingTokens.xs),
        ],
        Expanded(
          child: AppSearchField(
            controller: _text,
            focusNode: _focus,
            hint: l10n.searchHint,
            clearTooltip: l10n.searchClear,
            onSubmitted: _search,
            onCleared: () => _search(''),
            // Same container colour as the Overview search bar.
            backgroundColor: Theme.of(context).colorScheme.itemSurface,
            showLeadingIcon: false,
            textAlign: TextAlign.center,
          ),
        ),
        if (semanticAvailable) ...[
          const SizedBox(width: AppSpacingTokens.xs),
          AppIconButton(
            icon: Icons.auto_awesome_outlined,
            tooltip: l10n.semanticToggleOn,
            onPressed: () =>
                showSemanticSearchSheet(context, initialQuery: _text.text),
          ),
        ],
      ],
    );
  }
}
