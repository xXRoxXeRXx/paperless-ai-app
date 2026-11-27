import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_refresh.dart';
import '../../connection/presentation/capabilities_state_view.dart';
import 'overview_greeting.dart';
import 'overview_search.dart';
import 'overview_speed_dial.dart';
import 'recent_chats.dart';
import 'recent_documents.dart';

/// The Overview tab: the user's latest Documents and saved chats, with
/// a Speed-Dial button for scanning and uploading when the
/// [Capabilities] allow it.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const _BrandTitle(),
        bottom: const OverviewSearch(),
      ),
      floatingActionButton: const OverviewSpeedDial(),
      body: SafeArea(
        child: AppRefresh(
          // Saved chats update by themselves; Documents may have been
          // added elsewhere.
          onRefresh: () async {
            ref.invalidate(recentDocumentsProvider);
            await ref
                .read(recentDocumentsProvider.future)
                .then<void>((_) {}, onError: (_) {});
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacingTokens.md,
              vertical: AppSpacingTokens.lg,
            ),
            children: [
              const OverviewGreeting(),
              CapabilitiesStateView(
                builder: (context, capabilities) => capabilities.canRead
                    ? const RecentDocuments()
                    : const SizedBox.shrink(),
              ),
              const RecentChats(),
            ],
          ),
        ),
      ),
    );
  }
}

/// The logo mark with a large "Paperless-AI" beside it.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppBrandMark(),
        const SizedBox(width: AppSpacingTokens.sm),
        Flexible(
          child: Text(
            AppWordmark.name,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(
              color: context.ink.text,
              fontWeight: AppTypeTokens.emphasis,
            ),
          ),
        ),
      ],
    );
  }
}
