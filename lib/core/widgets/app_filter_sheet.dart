import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_tokens.dart';
import 'app_button.dart';
import 'app_button_group.dart';
import 'app_check_list_item.dart';
import 'app_list_item.dart';
import 'app_search_field.dart';
import 'app_sheet_layout.dart';

/// A kind of filter value whose options a filter sheet lists.
enum FilterCategory { tags, correspondent, documentType, storagePath, dates }

/// One option of a [FilterCategory] in an [AppFilterSheet].
class AppFilterOption {
  const AppFilterOption({
    required this.name,
    required this.checked,
    required this.onChanged,
    this.subtitle,
    this.trailingText,
  });

  /// What the search field matches.
  final String name;
  final bool checked;
  final ValueChanged<bool> onChanged;

  /// A second line, such as the option's Library.
  final String? subtitle;

  /// Short text at the end, such as a count.
  final String? trailingText;
}

/// The content of a filter sheet, the same for every list that can be
/// filtered (Documents, Archive Chat; `docs/design.md`, Filter sheets):
/// the title, a button group choosing the [categories] shown, and Done at
/// the bottom. For option categories, a search field narrows the options by
/// name above one segmented group of check rows; for [FilterCategory.dates],
/// the [dateRows] are shown directly as one segmented group without search.
/// Each change applies at once.
class AppFilterSheet extends StatefulWidget {
  const AppFilterSheet({
    super.key,
    required this.categories,
    required this.optionsOf,
    required this.dateRows,
    this.scroll,
    this.placeholder,
    this.emptyText,
  });

  /// The categories in the button group, the first one shown at first.
  final List<FilterCategory> categories;

  /// The options of a category, in the order they are listed.
  final List<AppFilterOption> Function(FilterCategory category) optionsOf;

  /// Rows choosing date ranges, such as Created.
  final List<Widget> dateRows;

  /// Shown in place of the options while they cannot be listed, such as
  /// while they load or after they failed to.
  final Widget? placeholder;

  /// The row shown when a category has no options at all.
  final String? emptyText;

  final ScrollController? scroll;

  @override
  State<AppFilterSheet> createState() => _AppFilterSheetState();
}

class _AppFilterSheetState extends State<AppFilterSheet> {
  late FilterCategory _category = widget.categories.first;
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

  String _label(AppLocalizations l10n, FilterCategory category) =>
      switch (category) {
        FilterCategory.tags => l10n.filterTags,
        FilterCategory.correspondent => l10n.filterCorrespondent,
        FilterCategory.documentType => l10n.filterDocumentType,
        FilterCategory.storagePath => l10n.filterStoragePath,
        FilterCategory.dates => l10n.filterDates,
      };

  String _hint(AppLocalizations l10n) => switch (_category) {
    FilterCategory.tags => l10n.filterSearchTags,
    FilterCategory.correspondent => l10n.filterSearchCorrespondents,
    FilterCategory.documentType => l10n.filterSearchDocumentTypes,
    FilterCategory.storagePath => l10n.filterSearchStoragePaths,
    FilterCategory.dates => '',
  };

  List<Widget> _optionRows(AppLocalizations l10n) {
    final all = widget.optionsOf(_category);
    final term = _search.text.trim().toLowerCase();
    final shown = term.isEmpty
        ? all
        : [
            for (final option in all)
              if (option.name.toLowerCase().contains(term)) option,
          ];
    return appListSegments([
      if (all.isEmpty && widget.emptyText != null)
        AppListItem(title: widget.emptyText!)
      else if (shown.isEmpty && all.isNotEmpty)
        AppListItem(title: l10n.filterNoMatches),
      for (final option in shown)
        AppCheckListItem(
          title: option.name,
          subtitle: option.subtitle,
          trailingText: option.trailingText,
          checked: option.checked,
          onChanged: option.onChanged,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSheetLayout(
      title: l10n.filterTitle,
      scroll: widget.scroll,
      actions: [
        AppButton(
          label: l10n.filterDone,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      children: [
        const SizedBox(height: AppSpacingTokens.md),
        AppButtonGroup<FilterCategory>(
          options: [
            for (final category in widget.categories)
              AppButtonGroupOption(
                value: category,
                label: _label(l10n, category),
              ),
          ],
          selected: _category,
          onChanged: (category) {
            setState(() => _category = category);
            _search.clear();
          },
        ),
        const SizedBox(height: AppSpacingTokens.md),
        if (_category == FilterCategory.dates)
          ...appListSegments(widget.dateRows)
        else ...[
          AppSearchField(
            controller: _search,
            hint: _hint(l10n),
            clearTooltip: l10n.searchClear,
          ),
          const SizedBox(height: AppSpacingTokens.sm),
          if (widget.placeholder case final placeholder?)
            placeholder
          else
            ..._optionRows(l10n),
        ],
      ],
    );
  }
}
