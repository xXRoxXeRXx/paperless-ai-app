import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../paging/cursor_list_controller.dart';
import 'app_list_footer.dart';

/// The last row of a cursor-paged list that has more pages: coming into
/// view it loads the next one, or, when that failed, says why with
/// [errorMessage] and a retry.
class AppLoadMoreFooter extends StatelessWidget {
  const AppLoadMoreFooter({
    super.key,
    required this.state,
    required this.errorMessage,
    required this.onLoadMore,
  });

  final CursorListState<Object?> state;

  /// What the list says when loading the next page failed with error.
  final String Function(Object error) errorMessage;

  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final error = state.loadMoreError;
    if (error != null) {
      return AppListFooter.error(
        message: errorMessage(error),
        actionLabel: AppLocalizations.of(context).tryAgain,
        onAction: onLoadMore,
      );
    }
    // The end of the list came into view: load the next page.
    if (!state.isLoadingMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) onLoadMore();
      });
    }
    return const AppListFooter.loading();
  }
}
