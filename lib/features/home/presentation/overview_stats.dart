import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../calendar/presentation/calendar_providers.dart';
import '../../documents/data/document_query.dart';
import '../../documents/data/documents_repository.dart';
import '../../documents/presentation/document_list_controller.dart';
import '../../documents/presentation/document_selection.dart';
import 'recent_documents.dart';

/// Rolling window in inclusive calendar days for the Overview's recent-added
/// and upcoming-deadlines counters.
const overviewStatsWindowDays = 7;

/// First local day (inclusive) of the rolling [overviewStatsWindowDays]-day
/// window ending on [now].
DateTime overviewRecentAddedCutoff(DateTime now) =>
    DateTime(now.year, now.month, now.day - (overviewStatsWindowDays - 1));

/// Last local day (inclusive) of the rolling [overviewStatsWindowDays]-day
/// window starting on [now].
DateTime overviewUpcomingDeadlinesEnd(DateTime now) =>
    DateTime(now.year, now.month, now.day + (overviewStatsWindowDays - 1));

/// One archive metric displayed in [OverviewStatsStrip].
@immutable
class StatCount {
  const StatCount(this.value, {this.approximate = false});

  final int value;

  /// True when the Instance reported a lower-bound / approximate total
  /// (for example in Companion Mode over a size threshold).
  final bool approximate;

  @override
  bool operator ==(Object other) =>
      other is StatCount &&
      other.value == value &&
      other.approximate == approximate;

  @override
  int get hashCode => Object.hash(value, approximate);
}

/// Total readable Documents for the Overview stats strip. Reuses
/// [recentDocumentsPageProvider] (0 extra requests when the Instance returns
/// `count`), falling back to [DocumentsRepository.countDocuments] when
/// `count` is null.
final overviewTotalDocumentsProvider = FutureProvider<StatCount>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return const StatCount(0);
  final page = await ref.watch(recentDocumentsPageProvider.future);
  if (page.count case final total?) return StatCount(total);
  final count = await repository.countDocuments(const DocumentQuery());
  return StatCount(
    count.total ?? page.items.length,
    approximate: count.approximate,
  );
}, retry: (_, _) => null);

/// Count of readable Documents added within the rolling last
/// [overviewStatsWindowDays] days (inclusive of today).
final overviewRecentAddedCountProvider = FutureProvider<StatCount>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return const StatCount(0);
  final from = overviewRecentAddedCutoff(ref.read(nowProvider)());
  final count = await repository.countDocuments(
    DocumentQuery(added: DayRange(from: from)),
  );
  return StatCount(count.total ?? 0, approximate: count.approximate);
}, retry: (_, _) => null);

/// Count of upcoming Calendar dates within the rolling next
/// [overviewStatsWindowDays] days (inclusive of today). Reuses
/// [allUpcomingEventsProvider] (0 extra requests).
final overviewUpcomingDeadlinesCountProvider = FutureProvider<StatCount>((
  ref,
) async {
  final events = await ref.watch(allUpcomingEventsProvider.future);
  final end = overviewUpcomingDeadlinesEnd(ref.read(nowProvider)());
  final count = events.where((e) => !e.day.isAfter(end)).length;
  return StatCount(count);
}, retry: (_, _) => null);

/// Compact, clickable single-row strip of archive counts shown below
/// `OverviewGreeting`. Only shows metrics the current [Capabilities] allow;
/// collapses away when none are permitted.
class OverviewStatsStrip extends ConsumerWidget {
  const OverviewStatsStrip({super.key, required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tiles = <Widget>[
      if (capabilities.canRead)
        _StatTile(
          key: const Key('overview-stat-total'),
          icon: Icons.description_outlined,
          label: l10n.homeStatsDocuments,
          count: ref.watch(overviewTotalDocumentsProvider),
          onTap: () {
            showAllDocuments(ref);
            ref.read(documentSelectionProvider.notifier).close();
            context.go(AppRoutes.documents);
          },
        ),
      if (capabilities.canRead)
        _StatTile(
          key: const Key('overview-stat-added'),
          icon: Icons.schedule_outlined,
          label: l10n.homeStatsAddedWeek,
          count: ref.watch(overviewRecentAddedCountProvider),
          onTap: () {
            final from = overviewRecentAddedCutoff(ref.read(nowProvider)());
            showDocumentsAddedSince(ref, from);
            ref.read(documentSelectionProvider.notifier).close();
            context.go(AppRoutes.documents);
          },
        ),
      if (capabilities.calendar.isAvailable)
        _StatTile(
          key: const Key('overview-stat-upcoming'),
          icon: Icons.event_outlined,
          label: l10n.homeStatsUpcomingWeek,
          count: ref.watch(overviewUpcomingDeadlinesCountProvider),
          onTap: () => context.push(AppRoutes.calendar),
        ),
    ];

    if (tiles.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacingTokens.md),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: AppCardTokens.gridSpacing),
              Expanded(child: tiles[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final AsyncValue<StatCount> count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final (valueText, valueColor) = switch (count) {
      AsyncData(:final value) => (
        '${value.approximate ? '~' : ''}'
            '${NumberFormat.decimalPattern(locale).format(value.value)}',
        colors.onSurface,
      ),
      AsyncError() => ('—', colors.onSurfaceVariant),
      _ => ('—', colors.outlineVariant),
    };

    return AppCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacingTokens.sm,
          vertical: AppSpacingTokens.smd,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: AppSizeTokens.iconSmall,
                  color: colors.primary,
                ),
                const SizedBox(width: AppSpacingTokens.xs),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        valueText,
                        maxLines: 1,
                        style: textTheme.titleLarge?.copyWith(
                          color: valueColor,
                          fontWeight: AppTypeTokens.emphasis,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacingTokens.xs),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
