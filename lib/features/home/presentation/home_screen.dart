import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import '../../upload/presentation/add_document_fab.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';
import 'upcoming_events.dart';
import 'user_avatar.dart';

/// The Overview tab: the next dates found in Documents (when the
/// Calendar is available), the user's latest Documents and saved chats, with
/// the FAB menu for scanning and uploading ([AddDocumentFab]) when the
/// [Capabilities] allow it.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const _BrandTitle(),
        actions: const [
          // The user's profile picture, level with the logo and title;
          // tapping it opens Settings.
          UserAvatar(),
          SizedBox(width: AppSpacingTokens.sm),
        ],
        bottom: const OverviewSearch(),
      ),
      floatingActionButton: const AddDocumentFab(),
      body: SafeArea(
        child: AppRefresh(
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
              if (ref.read(capabilitiesProvider).value?.calendar.isAvailable ??
                  false)
                ref
                    .read(upcomingEventsProvider.future)
                    .then<void>((_) {}, onError: (_) {}),
            ]);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: listPagePadding.copyWith(
              top: AppSpacingTokens.lg,
              bottom: AppSizeTokens.fabClearance,
            ),
            children: [
              const OverviewGreeting(),
              CapabilitiesStateView(
                builder: (context, capabilities) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
      ),
    );
  }
}

/// The logo mark with "Paperless-AI" beside it, in the app bar's title
/// style.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppBrandMark(),
        SizedBox(width: AppSpacingTokens.sm),
        Flexible(
          child: Text(AppWordmark.name, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
