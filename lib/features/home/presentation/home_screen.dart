import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_edge_to_edge_scaffold.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../chat/presentation/chat_history_controller.dart';
import '../../documents/presentation/pinned_documents_controller.dart';
import '../../documents/presentation/saved_views_controller.dart';
import '../../shell/presentation/app_shell.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'overview_stats.dart';
import 'pinned_documents.dart';
import 'pinned_saved_views.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';
import 'upcoming_events.dart';

/// The Overview tab: a floating search bar (with the user avatar inside its
/// trailing edge; full width on compact screens and capped at
/// [AppBreakpoints.readingWidth] on expanded screens) that scrolls away behind
/// a semi-transparent status bar, followed by the greeting, archive stats
/// (always right under the greeting), pinned Documents and saved views when
/// there are any, the next dates found in Documents (when the Calendar is
/// available), the user's latest Documents and saved chats (only where the
/// Instance Type has chat, so not on Paperless-ngx) — stacked in one
/// column on compact screens and arranged in two columns from
/// [AppBreakpoints.expanded] upward — with the FAB menu for scanning and
/// uploading ([AddDocumentFab]) when the [Capabilities] allow it.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    return AppEdgeToEdgeScaffold(
      floatingActionButton: const AddDocumentFab(),
      scrimKey: const Key('overview-status-bar-scrim'),
      body: SafeArea(
        top: false,
        child: AppRefresh(
          edgeOffset: statusBarHeight,
          // Saved chats update by themselves; Documents and their dates
          // may have been added elsewhere.
          onRefresh: () async {
            final capabilities = ref.read(capabilitiesProvider).current;
            ref
              ..invalidate(allUpcomingEventsProvider)
              ..invalidate(recentDocumentsPageProvider)
              ..invalidate(overviewCountedTotalProvider)
              ..invalidate(overviewRecentAddedCountProvider);
            await Future.wait([
              // A view just put in the navigation shows up too.
              ref
                  .refresh(savedViewsProvider.future)
                  .then<void>((_) {}, onError: (_) {}),
              if (capabilities?.canRead ?? true) ...[
                ref
                    .read(recentDocumentsProvider.future)
                    .then<void>((_) {}, onError: (_) {}),
                ref
                    .read(overviewRecentAddedCountProvider.future)
                    .then<void>((_) {}, onError: (_) {}),
              ],
              if (capabilities?.calendar.isAvailable ?? false)
                ref
                    .read(upcomingEventsProvider.future)
                    .then<void>((_) {}, onError: (_) {}),
            ]);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= AppBreakpoints.expanded;
              final hasMenu = AppShellMenu.maybeOpen(context) != null;
              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  FloatingSearchSliverAppBar(
                    leadingPadding: hasMenu
                        ? AppSpacingTokens.xs
                        : AppSpacingTokens.md,
                    trailingPadding: AppSpacingTokens.xs,
                    child: OverviewSearch(
                      maxSearchWidth: wide ? AppBreakpoints.readingWidth : null,
                    ),
                  ),
                  SliverPadding(
                    padding: listPagePadding.copyWith(
                      top: AppSpacingTokens.smd,
                      bottom: AppSizeTokens.fabClearance,
                    ),
                    sliver: SliverList.list(
                      children: wide
                          ? _buildExpandedSections(ref)
                          : _buildCompactSections(ref),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Whether there is a Chat tab, or chats kept on the device from when there
  /// was one: they can still be read and deleted.
  static bool _hasChat(WidgetRef ref) =>
      ref.watch(shownShellTabsProvider).contains(ShellTab.chat) ||
      (ref.watch(chatHistoryProvider).value?.isNotEmpty ?? false);

  /// The stats always sit right under the greeting, as on expanded
  /// screens; pinned Documents and saved views follow them when there are
  /// any.
  List<Widget> _buildCompactSections(WidgetRef ref) {
    final capabilities = ref.watch(capabilitiesProvider).current;
    return [
      const OverviewGreeting(),
      CapabilitiesStateView(
        builder: (context, capabilities) =>
            OverviewStatsStrip(capabilities: capabilities),
      ),
      const PinnedDocuments(),
      const PinnedSavedViews(),
      if (capabilities?.calendar.isAvailable ?? false) const UpcomingEvents(),
      if (capabilities?.canRead ?? false) const RecentDocuments(),
      if (_hasChat(ref)) const RecentChats(),
    ];
  }

  List<Widget> _buildExpandedSections(WidgetRef ref) {
    final capabilities = ref.watch(capabilitiesProvider).current;
    final hasPinned =
        (ref.watch(pinnedDocumentsProvider).value ?? const []).isNotEmpty ||
        pinnedSavedViews(ref.watch(savedViewsProvider).value ?? const [])
            .isNotEmpty;
    final showRecentDocuments = capabilities?.canRead ?? false;
    final showUpcomingEvents = capabilities?.calendar.isAvailable ?? false;
    final showRecentChats = _hasChat(ref);
    final hasPrimary = hasPinned || showRecentDocuments;
    final hasSecondary = showUpcomingEvents || showRecentChats;

    final primaryColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PinnedDocuments(),
        const PinnedSavedViews(),
        if (showRecentDocuments) const RecentDocuments(),
      ],
    );
    final secondaryColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showUpcomingEvents) const UpcomingEvents(),
        if (showRecentChats) const RecentChats(),
      ],
    );

    return [
      const OverviewGreeting(),
      CapabilitiesStateView(
        builder: (context, capabilities) =>
            OverviewStatsStrip(capabilities: capabilities),
      ),
      if (hasPrimary && hasSecondary)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: primaryColumn),
            const SizedBox(width: AppSpacingTokens.lg),
            Expanded(child: secondaryColumn),
          ],
        )
      // Nothing beside them (Paperless-ngx): the Documents take the width.
      else if (hasPrimary)
        primaryColumn
      else
        secondaryColumn,
    ];
  }
}
