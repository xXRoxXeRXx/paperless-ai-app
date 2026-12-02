import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_edge_to_edge_scaffold.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'overview_stats.dart';
import 'pinned_documents.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';
import 'upcoming_events.dart';

/// The Overview tab: a floating full-width search bar (with the user avatar
/// inside its trailing edge) that scrolls away behind a semi-transparent
/// status bar, followed by the greeting, the next dates found in Documents
/// (when the Calendar is available), the user's latest Documents and saved
/// chats, with the FAB menu for scanning and uploading ([AddDocumentFab])
/// when the [Capabilities] allow it.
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
            final capabilities = ref.read(capabilitiesProvider).value;
            ref
              ..invalidate(allUpcomingEventsProvider)
              ..invalidate(recentDocumentsPageProvider)
              ..invalidate(overviewRecentAddedCountProvider);
            await Future.wait([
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
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const FloatingSearchSliverAppBar(child: OverviewSearch()),
              SliverPadding(
                padding: listPagePadding.copyWith(
                  top: AppSpacingTokens.smd,
                  bottom: AppSizeTokens.fabClearance,
                ),
                sliver: SliverList.list(
                  children: [
                    const OverviewGreeting(),
                    const PinnedDocuments(),
                    CapabilitiesStateView(
                      builder: (context, capabilities) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OverviewStatsStrip(capabilities: capabilities),
                          if (capabilities.calendar.isAvailable)
                            const UpcomingEvents(),
                          if (capabilities.canRead) const RecentDocuments(),
                        ],
                      ),
                    ),
                    const RecentChats(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
