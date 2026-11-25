import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/document_query.dart';
import 'document_list_controller.dart';
import 'document_row.dart';

/// The scrolling Document list with its loading, empty and error states.
/// Loads the next page when its end comes into view; pull to refresh.
class DocumentListView extends ConsumerWidget {
  const DocumentListView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(documentListProvider);
    final list = ref.read(documentListProvider.notifier);
    final loaded = state.value;

    // A failed pull to refresh keeps the rows; say so without hiding them.
    ref.listen(documentListProvider.select((s) => s.value?.refreshError), (
      _,
      error,
    ) {
      if (error == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.documentsRefreshFailed(_errorText(l10n, error))),
        ),
      );
    });

    if (state.hasError && !state.isLoading) {
      return _scrollableState(
        list.refresh,
        AppStateView.error(
          title: l10n.documentsLoadFailed,
          message: _errorText(l10n, state.error),
          actionLabel: l10n.documentsTryAgain,
          onAction: () => ref.invalidate(documentListProvider),
        ),
      );
    }
    if (loaded == null || (state.isLoading && !state.isRefreshing)) {
      return const AppStateView.loading();
    }
    if (loaded.items.isEmpty) {
      final narrowed = ref.watch(
        documentQueryProvider.select(
          (q) => q.copyWith(sort: DocumentSort.newestCreated) != _unnarrowed,
        ),
      );
      return _scrollableState(
        list.refresh,
        narrowed
            ? AppStateView(
                icon: Icons.search_off,
                title: l10n.searchNoResultsTitle,
                message: l10n.searchNoResultsBody,
              )
            : AppStateView(
                icon: Icons.inbox_outlined,
                title: l10n.documentsEmptyTitle,
                message: l10n.documentsEmptyBody,
              ),
      );
    }

    return AppRefresh(
      onRefresh: list.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: loaded.items.length + (loaded.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < loaded.items.length) {
            return DocumentRowTile(row: loaded.items[index]);
          }
          if (loaded.loadMoreError != null) {
            return _LoadMoreFailed(onRetry: list.loadMore);
          }
          // The end of the list came into view: load the next page.
          if (!loaded.isLoadingMore) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) list.loadMore();
            });
          }
          return const Padding(
            padding: EdgeInsets.all(AppSpacingTokens.lg),
            child: Center(child: CircularProgressIndicator()),
          );
        },
      ),
    );
  }

  /// The query without search or filters; anything else narrows the list.
  static const _unnarrowed = DocumentQuery();

  /// A state that can still be pulled to refresh.
  static Widget _scrollableState(
    Future<void> Function() onRefresh,
    Widget child,
  ) => AppRefresh(
    onRefresh: onRefresh,
    child: CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [SliverFillRemaining(hasScrollBody: false, child: child)],
    ),
  );

  static String _errorText(AppLocalizations l10n, Object? error) =>
      error is InstanceError
      ? instanceErrorText(l10n, error)
      : l10n.errorUnexpected;
}

class _LoadMoreFailed extends StatelessWidget {
  const _LoadMoreFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacingTokens.lg),
      child: Column(
        children: [
          Text(l10n.documentsLoadMoreFailed, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacingTokens.sm),
          AppButton(
            label: l10n.documentsTryAgain,
            icon: Icons.refresh,
            style: AppButtonStyle.text,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}
