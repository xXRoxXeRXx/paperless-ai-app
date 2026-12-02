import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_tokens.dart';
import 'app_button.dart';
import 'app_check_list_item.dart';
import 'app_list_item.dart';
import 'app_search_field.dart';
import 'app_sheet_layout.dart';

/// The content of a sheet picking names from a list, such as the tags or
/// the correspondent of a Document: the [title], a search field that
/// narrows the [options] by name, one segmented group of check rows, and
/// [actionLabel] full width at the bottom, which closes the sheet with the
/// picked names (dismissing it closes it with null).
///
/// With [multiple] the user picks any number of options. Otherwise the
/// user picks one, or the [noneLabel] row (listed first) for none.
/// [onChanged], when given, reports each change at once. With
/// [startUnpicked] nothing (not even the [noneLabel] row) is checked at
/// first and the button stays disabled until the user picks a row, so the
/// sheet cannot be confirmed by accident.
class AppOptionPickerSheet extends StatefulWidget {
  const AppOptionPickerSheet({
    super.key,
    required this.title,
    required this.searchHint,
    required this.options,
    required this.selected,
    this.onChanged,
    this.multiple = false,
    this.startUnpicked = false,
    this.noneLabel,
    this.actionLabel,
    this.scroll,
  });

  final String title;
  final String searchHint;

  /// The names to pick from, in the order they are listed.
  final List<String> options;

  /// The names picked when the sheet opens.
  final Set<String> selected;
  final ValueChanged<Set<String>>? onChanged;
  final bool multiple;
  final bool startUnpicked;

  /// The row standing for no option (single choice only); null lists none.
  final String? noneLabel;

  /// The label of the button that closes the sheet; Done when null.
  final String? actionLabel;

  final ScrollController? scroll;

  @override
  State<AppOptionPickerSheet> createState() => _AppOptionPickerSheetState();
}

class _AppOptionPickerSheetState extends State<AppOptionPickerSheet> {
  late Set<String> _selected = {...widget.selected};

  /// The user has picked something, or the sheet did not ask them to.
  late bool _picked = !widget.startUnpicked;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set(String name, bool checked) {
    setState(() {
      _picked = true;
      if (!widget.multiple) _selected = {};
      if (checked) {
        _selected.add(name);
      } else {
        _selected.remove(name);
      }
    });
    widget.onChanged?.call({..._selected});
  }

  void _clear() {
    setState(() {
      _picked = true;
      _selected = {};
    });
    widget.onChanged?.call({});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final term = _search.text.trim().toLowerCase();
    final shown = [
      for (final name in widget.options)
        if (term.isEmpty || name.toLowerCase().contains(term)) name,
    ];
    final none = widget.multiple ? null : widget.noneLabel;
    return AppSheetLayout(
      title: widget.title,
      scroll: widget.scroll,
      actions: [
        AppButton(
          label: widget.actionLabel ?? l10n.filterDone,
          onPressed: _picked
              ? () => Navigator.of(context).pop({..._selected})
              : null,
        ),
      ],
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        AppSearchField(
          controller: _search,
          hint: widget.searchHint,
          clearTooltip: l10n.searchClear,
        ),
        const SizedBox(height: AppSpacingTokens.sm),
        ...appListSegments([
          if (none != null && term.isEmpty)
            AppCheckListItem(
              title: none,
              checked: _picked && _selected.isEmpty,
              onChanged: (_) => _clear(),
            ),
          if (shown.isEmpty) AppListItem(title: l10n.filterNoMatches),
          for (final name in shown)
            AppCheckListItem(
              title: name,
              checked: _selected.contains(name),
              onChanged: (checked) => _set(name, checked),
            ),
        ]),
      ],
    );
  }
}
