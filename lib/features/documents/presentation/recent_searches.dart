import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/search_history/search_history_controller.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../l10n/generated/app_localizations.dart';

export '../../../core/search_history/search_history_controller.dart'
    show SearchKind, searchHistoryProvider;

/// The Recent Searches in [history] that start with what is [typed],
/// ignoring case, leaving out the one [typed] already is.
List<String> recentSearchesMatching(List<String> history, String typed) {
  final prefix = typed.trim().toLowerCase();
  return [
    for (final query in history)
      if (query.toLowerCase().startsWith(prefix) &&
          query.toLowerCase() != prefix)
        query,
  ];
}

/// The Recent Searches of [kind] in [queries] (newest first), under a
/// "Recent searches" heading with Clear, which removes every Recent Search
/// of [kind]. Each row searches its words again on tap ([onPick]) and can
/// be removed on its own. Shows nothing for no [queries].
class RecentSearches extends ConsumerWidget {
  const RecentSearches({
    super.key,
    required this.kind,
    required this.queries,
    required this.onPick,
  });

  final SearchKind kind;
  final List<String> queries;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (queries.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final history = ref.read(searchHistoryProvider(kind).notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeading(
          l10n.recentSearches,
          action: AppButton(
            label: l10n.recentSearchesClear,
            onPressed: history.clear,
            style: AppButtonStyle.text,
          ),
        ),
        AppSegmentedList(
          children: [
            for (final query in queries)
              AppListItem(
                key: ValueKey('recent-search-$query'),
                title: query,
                titleMaxLines: 1,
                leading: const AppListLeading.icon(Icons.history),
                trailing: AppListTrailing.widget(
                  AppIconButton(
                    icon: Icons.close,
                    tooltip: l10n.recentSearchRemove,
                    onPressed: () => history.remove(query),
                  ),
                ),
                onTap: () => onPick(query),
              ),
          ],
        ),
      ],
    );
  }
}
