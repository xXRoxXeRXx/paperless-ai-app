import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';
import 'upcoming_events.dart';
import 'user_avatar.dart';

/// The Overview tab: a floating app bar (logo, search bar and user avatar)
/// that scrolls away behind a semi-transparent status bar, followed by the
/// greeting, the next dates found in Documents (when the Calendar is
/// available), the user's latest Documents and saved chats, with the FAB menu
/// for scanning and uploading ([AddDocumentFab]) when the [Capabilities]
/// allow it.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final brightness = theme.brightness;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: brightness,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        floatingActionButton: const AddDocumentFab(),
        body: Stack(
          children: [
            SafeArea(
              top: false,
              child: AppRefresh(
                edgeOffset: statusBarHeight,
                // Saved chats update by themselves; Documents and their dates
                // may have been added elsewhere.
                onRefresh: () async {
                  ref
                    ..invalidate(upcomingEventsProvider)
                    ..invalidate(recentDocumentsProvider);
                  await Future.wait([
                    ref
                        .read(recentDocumentsProvider.future)
                        .then<void>((_) {}, onError: (_) {}),
                    if (ref
                            .read(capabilitiesProvider)
                            .value
                            ?.calendar
                            .isAvailable ??
                        false)
                      ref
                          .read(upcomingEventsProvider.future)
                          .then<void>((_) {}, onError: (_) {}),
                  ]);
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      floating: true,
                      automaticallyImplyLeading: false,
                      titleSpacing: 0,
                      toolbarHeight:
                          AppSizeTokens.searchBar + AppSpacingTokens.sm,
                      systemOverlayStyle: overlayStyle,
                      title: const Padding(
                        padding: EdgeInsets.fromLTRB(
                          AppSpacingTokens.md,
                          AppSpacingTokens.sm,
                          AppSpacingTokens.sm,
                          0,
                        ),
                        child: Row(
                          children: [
                            AppBrandMark(),
                            SizedBox(width: AppSpacingTokens.smd),
                            Expanded(child: OverviewSearch()),
                            SizedBox(width: AppSpacingTokens.xs),
                            // The user's profile picture, level with the logo
                            // and search bar; tapping it opens Settings.
                            UserAvatar(),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: listPagePadding.copyWith(
                        top: AppSpacingTokens.smd,
                        bottom: AppSizeTokens.fabClearance,
                      ),
                      sliver: SliverList.list(
                        children: [
                          const OverviewGreeting(),
                          CapabilitiesStateView(
                            builder: (context, capabilities) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (capabilities.calendar.isAvailable)
                                  const UpcomingEvents(),
                                if (capabilities.canRead)
                                  const RecentDocuments(),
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
            // Semi-transparent status bar scrim over scrolling content once
            // the floating app bar slides away, matching Gmail's edge-to-edge
            // top bar behaviour.
            if (statusBarHeight > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: statusBarHeight,
                child: IgnorePointer(
                  child: ColoredBox(
                    key: const Key('overview-status-bar-scrim'),
                    color: theme.scaffoldBackgroundColor.withValues(
                      alpha: AppOpacityTokens.statusBarScrim,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
