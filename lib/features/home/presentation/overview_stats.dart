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
/// `count`), falling back to [overviewCountedTotalProvider] when `count` is
/// null.
///
/// Maps the state of its source instead of awaiting it: that way it keeps
/// its value while the source is refreshed, and drops it when the Account
/// changes.
final overviewTotalDocumentsProvider = Provider<AsyncValue<StatCount>>((ref) {
  final page = ref.watch(recentDocumentsPageProvider);
  if (page case AsyncData(value: final loaded)
      when loaded.count == null &&
          ref.watch(documentsRepositoryProvider) != null) {
    return ref
        .watch(overviewCountedTotalProvider)
        .whenData(
          (count) => StatCount(
            count.total ?? loaded.items.length,
            approximate: count.approximate,
          ),
        );
  }
  return page.whenData((loaded) => StatCount(loaded.count ?? 0));
});

/// The total of readable Documents counted by a request of its own, for
/// Instances whose Document pages come without `count`. Refresh it together
/// with [recentDocumentsPageProvider].
final overviewCountedTotalProvider = FutureProvider<DocumentCount>((ref) async {
  final repository = ref.watch(documentsRepositoryProvider);
  if (repository == null) return const DocumentCount(0);
  return repository.countDocuments(const DocumentQuery());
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
/// [allUpcomingEventsProvider] (0 extra requests) and maps its state, as
/// [overviewTotalDocumentsProvider] does.
final overviewUpcomingDeadlinesCountProvider = Provider<AsyncValue<StatCount>>((
  ref,
) {
  final end = overviewUpcomingDeadlinesEnd(ref.read(nowProvider)());
  return ref
      .watch(allUpcomingEventsProvider)
      .whenData(
        (events) => StatCount(events.where((e) => !e.day.isAfter(end)).length),
      );
});

/// Clickable archive counts shown below `OverviewGreeting`: a large card in
/// the accent colour with the total of Documents, beside the smaller ones
/// stacked on top of each other. Only shows metrics the current
/// [Capabilities] allow; collapses away when none are permitted.
class OverviewStatsStrip extends ConsumerWidget {
  const OverviewStatsStrip({super.key, required this.capabilities});

  final Capabilities capabilities;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final hero = capabilities.canRead
        ? _HeroStat(
            key: const Key('overview-stat-total'),
            label: l10n.homeStatsDocuments,
            count: ref.watch(overviewTotalDocumentsProvider),
            onTap: () {
              showAllDocuments(ref);
              ref.read(documentSelectionProvider.notifier).close();
              context.go(AppRoutes.documents);
            },
          )
        : null;
    final tiles = <Widget>[
      if (capabilities.canRead)
        _StatTile(
          key: const Key('overview-stat-added'),
          icon: Icons.bolt,
          iconBackground: colors.primaryContainer,
          iconColor: colors.onPrimaryContainer,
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
          icon: Icons.event,
          iconBackground: colors.tertiaryContainer,
          iconColor: colors.onTertiaryContainer,
          label: l10n.homeStatsUpcomingWeek,
          count: ref.watch(overviewUpcomingDeadlinesCountProvider),
          onTap: () => context.push(AppRoutes.calendar),
        ),
    ];

    if (tiles.isEmpty) return const SizedBox.shrink();

    final stack = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(height: AppCardTokens.gridSpacing),
          // Beside the large card the small ones share its height.
          if (hero == null) tiles[i] else Expanded(child: tiles[i]),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacingTokens.md),
      child: hero == null
          ? stack
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: AppStatsTokens.heroFlex, child: hero),
                  const SizedBox(width: AppCardTokens.gridSpacing),
                  Expanded(flex: AppStatsTokens.tileFlex, child: stack),
                ],
              ),
            ),
    );
  }
}

/// [count] as shown in a stat: the number, "~" before an approximate one,
/// or a dash while it first loads or when it failed. A refresh keeps the
/// number until the new one arrives.
String _countText(BuildContext context, AsyncValue<StatCount> count) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return switch (count) {
    AsyncData(:final value) =>
      '${value.approximate ? '~' : ''}'
          '${NumberFormat.decimalPattern(locale).format(value.value)}',
    _ => '—',
  };
}

/// The number of a stat on one line, scaled down where it does not fit.
class _StatNumber extends StatelessWidget {
  const _StatNumber(this.text, {required this.style, required this.color});

  final String text;
  final TextStyle? style;
  final Color color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      text,
      maxLines: 1,
      style: style?.copyWith(
        color: color,
        fontWeight: AppTypeTokens.strongEmphasis,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

/// The rounded box behind the icon of a stat.
class _StatIcon extends StatelessWidget {
  const _StatIcon(this.icon, {required this.background, required this.color});

  final IconData icon;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: AppStatsTokens.iconBox,
    height: AppStatsTokens.iconBox,
    decoration: BoxDecoration(
      color: background,
      borderRadius: const BorderRadius.all(
        Radius.circular(AppStatsTokens.iconBoxRadius),
      ),
    ),
    child: Icon(icon, size: AppSizeTokens.iconSmall, color: color),
  );
}

/// The large card with the total of Documents, on a gradient from the
/// accent colour to `tertiary`.
class _HeroStat extends StatelessWidget {
  const _HeroStat({
    super.key,
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final AsyncValue<StatCount> count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    return AppCard(
      onTap: onTap,
      radius: AppStatsTokens.heroRadius,
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [colors.primary, colors.tertiary],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -AppStatsTokens.heroArtOverhang,
            bottom: -AppStatsTokens.heroArtOverhang,
            child: Icon(
              Icons.description,
              size: AppStatsTokens.heroArtSize,
              color: colors.onPrimary.withValues(
                alpha: AppStatsTokens.heroArtOpacity,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppStatsTokens.heroMinHeight,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppCardTokens.contentPadding),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatIcon(
                    Icons.folder_open,
                    background: colors.onPrimary.withValues(
                      alpha: AppStatsTokens.heroIconBoxOpacity,
                    ),
                    color: colors.onPrimary,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpacingTokens.sm),
                      _StatNumber(
                        _countText(context, count),
                        style: textTheme.headlineMedium,
                        color: colors.onPrimary,
                      ),
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small card with one count beside its icon.
class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.label,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String label;
  final AsyncValue<StatCount> count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    return AppCard(
      onTap: onTap,
      radius: AppStatsTokens.tileRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppCardTokens.contentPadding,
          vertical: AppSpacingTokens.sm,
        ),
        child: Row(
          children: [
            _StatIcon(icon, background: iconBackground, color: iconColor),
            const SizedBox(width: AppSpacingTokens.sm),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatNumber(
                    _countText(context, count),
                    style: textTheme.titleLarge,
                    color: count is AsyncData<StatCount>
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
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
          ],
        ),
      ),
    );
  }
}
