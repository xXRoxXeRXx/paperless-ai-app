import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/cache/cache_limit.dart';
import '../../../../core/format/byte_size.dart';
import '../../../../core/widgets/app_choice_list_item.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_tonal_icon.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_group.dart';

/// The cache: clearing it now (showing how much it holds) and its limit.
class CacheSettings extends ConsumerWidget {
  const CacheSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    String format(int bytes) => formatByteSize(bytes, locale);
    final size = ref.watch(cacheSizeProvider).value;
    final limit = ref.watch(cacheLimitProvider).value;

    return SettingsGroup(
      children: [
        AppListItem(
          leadingIcon: Icons.delete_sweep_outlined,
          leadingIconTone: AppIconTone.primary,
          title: l10n.cacheClear,
          subtitle: size == null ? null : l10n.cacheUsed(format(size)),
          onTap: ref.read(cacheLimitProvider.notifier).clear,
        ),
        AppChoiceListItem<int>(
          leadingIcon: Icons.data_usage,
          leadingIconTone: AppIconTone.primary,
          title: l10n.cacheLimit,
          tooltip: l10n.cacheLimitChange,
          choices: cacheLimitOptions,
          label: format,
          value: limit,
          onSelected: ref.read(cacheLimitProvider.notifier).select,
        ),
      ],
    );
  }
}
