import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/cache/app_cache.dart';
import '../../../../core/cache/cache_limit.dart';
import '../../../../core/format/byte_size.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_list_item.dart';
import '../../../../core/widgets/app_menu_button.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../settings_section.dart';

/// How much the cache holds on the device, read afresh each time Settings
/// shows it.
final cacheSizeProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(appCacheProvider).size(),
);

/// The limits the user can pick for the cache.
const cacheLimitOptions = [
  100 * 1024 * 1024,
  250 * 1024 * 1024,
  500 * 1024 * 1024,
  1024 * 1024 * 1024,
  2048 * 1024 * 1024,
];

/// The cache: its size, its limit, and a way to clear it now.
class CacheSettings extends ConsumerWidget {
  const CacheSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    String format(int bytes) => formatByteSize(bytes, locale);
    final size = ref.watch(cacheSizeProvider).value;
    final limit = ref.watch(cacheLimitProvider).value;

    return SettingsSection(
      title: l10n.cacheSectionTitle,
      children: [
        AppCard(
          padded: false,
          child: Column(
            children: [
              AppListItem(
                leadingIcon: Icons.storage_outlined,
                title: l10n.cacheSize,
                subtitle: size == null ? null : format(size),
              ),
              AppListItem(
                leadingIcon: Icons.data_usage,
                title: l10n.cacheLimit,
                subtitle: limit == null ? null : format(limit),
                trailing: limit == null
                    ? null
                    : AppMenuButton<int>(
                        icon: Icons.expand_more,
                        tooltip: l10n.cacheLimitChange,
                        options: [
                          // A limit stored by an earlier version stays
                          // pickable.
                          for (final option in {...cacheLimitOptions, limit})
                            AppMenuOption(value: option, label: format(option)),
                        ],
                        selected: limit,
                        onSelected: ref
                            .read(cacheLimitProvider.notifier)
                            .select,
                      ),
              ),
            ],
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.cacheClear,
            icon: Icons.delete_sweep_outlined,
            style: AppButtonStyle.text,
            onPressed: () async {
              await ref.read(appCacheProvider).clear();
              ref.invalidate(cacheSizeProvider);
            },
          ),
        ),
      ],
    );
  }
}
