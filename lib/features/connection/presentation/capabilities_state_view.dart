import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shows [builder] with the current [Capabilities]; while they are
/// detected for the first time, or when that failed, a group of rows says
/// so the way the Instance page does: a "checking" row, or the failure
/// and a "check again" row. Shows nothing while disconnected.
class CapabilitiesStateView extends ConsumerWidget {
  const CapabilitiesStateView({
    super.key,
    required this.builder,
    this.padding = const EdgeInsets.only(top: AppSpacingTokens.lg),
  });

  final Widget Function(BuildContext context, Capabilities capabilities)
  builder;

  /// Space around the "checking" and failure rows; a screen without a
  /// side gutter of its own passes [listPagePadding] in here.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(capabilitiesProvider);

    if (state.hasError && !state.isLoading) {
      return Padding(
        padding: padding,
        child: AppSegmentedList(
          children: [
            AppListItem(
              leading: const AppListLeading.tonalIcon(
                Icons.error_outline,
                tone: AppIconTone.error,
              ),
              title: l10n.capabilitiesCheckFailed,
              subtitle: errorText(l10n, state.error),
            ),
            AppListItem(
              leading: const AppListLeading.tonalIcon(
                Icons.refresh,
                tone: AppIconTone.secondary,
              ),
              title: l10n.capabilitiesCheckAgain,
              onTap: () => ref.read(capabilitiesProvider.notifier).recheck(),
            ),
          ],
        ),
      );
    }
    final capabilities = state.value;
    if (capabilities != null) return builder(context, capabilities);
    if (!state.isLoading) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: AppSegmentedList(
        children: [
          AppListItem(
            leading: const AppListLeading.widget(
              SizedBox.square(
                dimension: AppSizeTokens.tonalIcon,
                child: Padding(
                  padding: EdgeInsets.all(AppSpacingTokens.sm),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
            title: l10n.homeCapabilitiesChecking,
          ),
        ],
      ),
    );
  }
}
