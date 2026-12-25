import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../instance/instance_error_text.dart';
import '../widgets/app_state_view.dart';
import 'capabilities.dart';
import 'capabilities_text.dart';

/// A function with a screen of its own, which [CapabilitiesGate] shows only
/// when the [Capabilities] allow it.
enum GatedFunction { calendar, trash, metadata, shareLinksOverview }

/// The body of a screen that needs [function]: shows [builder] once the
/// [Capabilities] of the current connection allow it. Until then a
/// whole-area state says that they are being detected, that this failed
/// (with "check again"), or why the function is not available.
///
/// [builder] runs only while the function is available. It gets the gate's
/// own ref, so what it watches there is not requested before.
class CapabilitiesGate extends ConsumerWidget {
  const CapabilitiesGate({
    super.key,
    required this.function,
    required this.builder,
  });

  final GatedFunction function;
  final Widget Function(
    BuildContext context,
    WidgetRef ref,
    Capabilities capabilities,
  )
  builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(capabilitiesProvider);
    if (state.detectionFailed) {
      return AppStateView.error(
        title: l10n.capabilitiesCheckFailed,
        message: errorText(l10n, state.error),
        actionLabel: l10n.capabilitiesCheckAgain,
        onAction: () => ref.read(capabilitiesProvider.notifier).recheck(),
      );
    }
    final capabilities = state.current;
    if (capabilities == null) return const AppStateView.loading();
    return _unavailableView(l10n, capabilities) ??
        builder(context, ref, capabilities);
  }

  /// Why [function] is not available; null when it is.
  Widget? _unavailableView(AppLocalizations l10n, Capabilities capabilities) {
    final (:icon, :title, :badge, :reason) = switch (function) {
      GatedFunction.calendar => (
        icon: Icons.calendar_month_outlined,
        title: l10n.calendarTitle,
        badge: l10n.chatUnavailableBadge,
        reason: unavailableReasonText(
          l10n,
          capabilities.calendar,
          missingPermission: l10n.accessCalendarMissingPermission,
          disabledOnInstance: l10n.accessCalendarDisabled,
        ),
      ),
      GatedFunction.trash => (
        icon: Icons.delete_outline,
        title: l10n.trashTitle,
        badge: null,
        reason: unavailableReasonText(
          l10n,
          capabilities.trash,
          missingPermission: l10n.trashMissingPermission,
          disabledOnInstance: l10n.trashUnavailable,
        ),
      ),
      GatedFunction.metadata => (
        icon: Icons.label_outline,
        title: l10n.metadataTitle,
        badge: null,
        reason: capabilities.canRead ? null : l10n.metadataMissingPermission,
      ),
      GatedFunction.shareLinksOverview => (
        icon: Icons.link_off,
        title: l10n.shareLinks,
        badge: null,
        reason: capabilities.shareLinksOverview
            ? null
            : l10n.shareLinksOverviewUnavailable,
      ),
    };
    if (reason == null) return null;
    return AppStateView(
      icon: icon,
      title: title,
      badge: badge,
      message: reason,
    );
  }
}
