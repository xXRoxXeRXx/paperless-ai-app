import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/account_work.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_button_group.dart';
import '../../../core/widgets/app_load_more_footer.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_snack_bar.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../shell/presentation/app_shell.dart';
import '../data/share_link.dart';
import 'share_link_row.dart';
import 'share_links_overview_controller.dart';

/// App-wide Share Links overview across all writable Libraries: lets the user
/// audit active or expired Share Links, open their Document, copy or share
/// active URLs, and revoke links.
class ShareLinksOverviewScreen extends ConsumerStatefulWidget {
  const ShareLinksOverviewScreen({super.key, this.asTab = false});

  /// Shown as a tab of the App Shell (Paperless-ngx): the app bar leads
  /// with the navigation menu button instead of a back button.
  final bool asTab;

  @override
  ConsumerState<ShareLinksOverviewScreen> createState() =>
      _ShareLinksOverviewScreenState();
}

class _ShareLinksOverviewScreenState
    extends ConsumerState<ShareLinksOverviewScreen> {
  var _filter = ShareLinksFilter.active;
  var _busy = false;

  Future<void> _onLinkAction(ShareLink link, ShareLinkAction action) {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    return handleShareLinkAction(
      context,
      ref,
      link,
      action,
      onRevoke: () async {
        if (_busy) return;
        setState(() => _busy = true);
        try {
          await ref
              .read(shareLinksOverviewProvider(_filter).notifier)
              .revoke(link);
          showAppSnackBar(messenger, l10n.shareLinksRevoked);
        } on AccountChanged {
          // Nothing to tell: the user left the Account.
        } catch (error) {
          showAppSnackBar(
            messenger,
            l10n.shareLinksRevokeFailed(errorText(l10n, error)),
          );
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final capsAsync = ref.watch(capabilitiesProvider);
    final caps = capsAsync.current;
    if (caps == null || !caps.shareLinksOverview) {
      return Scaffold(
        appBar: _appBar(l10n),
        body: _buildCapabilityState(l10n, capsAsync),
      );
    }
    return _buildOverview(context, l10n);
  }

  PreferredSizeWidget _appBar(AppLocalizations l10n) => AppBar(
    leading: widget.asTab ? const AppShellMenuButton() : null,
    title: Text(l10n.shareLinks),
  );

  /// The loading, error or unavailable view while the Capabilities do not
  /// allow the overview, so the screen never asks for Share Links then.
  Widget _buildCapabilityState(
    AppLocalizations l10n,
    AsyncValue<Capabilities?> capsAsync,
  ) {
    if (capsAsync.detectionFailed) {
      return AppStateView.error(
        title: l10n.capabilitiesCheckFailed,
        message: errorText(l10n, capsAsync.error),
        actionLabel: l10n.capabilitiesCheckAgain,
        onAction: () => ref.read(capabilitiesProvider.notifier).recheck(),
      );
    }
    if (capsAsync.current == null) return const AppStateView.loading();
    return AppStateView(
      icon: Icons.link_off,
      title: l10n.shareLinks,
      message: l10n.shareLinksOverviewUnavailable,
    );
  }

  Widget _buildOverview(BuildContext context, AppLocalizations l10n) {
    final provider = shareLinksOverviewProvider(_filter);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    ref.listen(provider.select((s) => s.value?.refreshError), (_, error) {
      if (error == null) return;
      showAppSnackBar(
        ScaffoldMessenger.of(context),
        l10n.shareLinksOverviewRefreshFailed(errorText(l10n, error)),
        waitForCurrent: true,
      );
    });

    return Scaffold(
      appBar: _appBar(l10n),
      body: AppRefresh(
        onRefresh: controller.refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacingTokens.md,
                  vertical: AppSpacingTokens.sm,
                ),
                child: AppButtonGroup<ShareLinksFilter>(
                  options: [
                    AppButtonGroupOption(
                      value: ShareLinksFilter.active,
                      label: l10n.shareLinksFilterActive,
                    ),
                    AppButtonGroupOption(
                      value: ShareLinksFilter.expired,
                      label: l10n.shareLinksFilterExpired,
                    ),
                  ],
                  selected: _filter,
                  onChanged: (next) => setState(() => _filter = next),
                ),
              ),
            ),
            _buildListSliver(context, l10n, state, controller),
          ],
        ),
      ),
    );
  }

  Widget _buildListSliver(
    BuildContext context,
    AppLocalizations l10n,
    AsyncValue<ShareLinksOverviewState> state,
    ShareLinksOverviewController controller,
  ) {
    if (state.hasError && !state.isLoading) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppStateView.error(
          title: l10n.shareLinksLoadFailed,
          message: errorText(l10n, state.error),
          actionLabel: l10n.tryAgain,
          onAction: () => ref.invalidate(shareLinksOverviewProvider(_filter)),
        ),
      );
    }
    final loaded = state.value;
    if (loaded == null || (state.isLoading && !state.isRefreshing)) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: AppStateView.loading(),
      );
    }
    if (loaded.items.isEmpty && !loaded.hasMore) {
      final isExpired = _filter == ShareLinksFilter.expired;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppStateView(
          icon: Icons.link_off,
          title: isExpired
              ? l10n.shareLinksOverviewEmptyExpiredTitle
              : l10n.shareLinksOverviewEmptyActiveTitle,
          message: isExpired
              ? l10n.shareLinksOverviewEmptyExpiredBody
              : l10n.shareLinksOverviewEmptyActiveBody,
        ),
      );
    }
    return SliverPadding(
      padding: listPagePadding,
      sliver: SliverList.builder(
        itemCount: loaded.items.length + (loaded.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < loaded.items.length) {
            final link = loaded.items[index];
            return appListSegment(
              index: index,
              count: loaded.items.length,
              child: ShareLinkRow(
                key: ValueKey(link.id),
                link: link,
                enabled: !_busy,
                showDocumentTitle: true,
                canRevoke:
                    ref
                        .watch(capabilitiesProvider)
                        .current
                        ?.canRevokeShareLinks ??
                    false,
                onTap: () =>
                    context.push(AppRoutes.documentDetail(link.documentId)),
                onAction: (action) => _onLinkAction(link, action),
              ),
            );
          }
          return AppLoadMoreFooter(
            state: loaded,
            errorMessage: (error) =>
                l10n.shareLinksOverviewLoadMoreFailed(errorText(l10n, error)),
            onLoadMore: controller.loadMore,
          );
        },
      ),
    );
  }
}
