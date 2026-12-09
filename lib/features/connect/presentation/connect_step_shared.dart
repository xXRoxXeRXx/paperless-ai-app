import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities_text.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/instance/instance_type.dart';
import '../../../core/instance/instance_url.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'connect_flow_controller.dart';

/// Displays the confirmed Instance URL, and the Instance Type found there,
/// at the top of the sign-in and 2FA steps.
class ConnectUrlSummary extends StatelessWidget {
  const ConnectUrlSummary({
    super.key,
    required this.url,
    required this.instanceType,
  });

  final InstanceUrl url;
  final InstanceType instanceType;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppSegmentedList(
      children: [
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.dns_outlined,
            tone: AppIconTone.secondary,
          ),
          title: l10n.connectUrlLabel,
          subtitle: url.toString(),
        ),
        AppListItem(
          leading: const AppListLeading.tonalIcon(
            Icons.verified_outlined,
            tone: AppIconTone.secondary,
          ),
          title: l10n.connectInstanceTypeLabel,
          subtitle: instanceTypeText(l10n, instanceType),
        ),
      ],
    );
  }
}

/// Shows either the in-progress spinner row or the error row for a connect step.
class ConnectStatusSection extends StatelessWidget {
  const ConnectStatusSection({
    super.key,
    required this.flow,
    required this.busyTitle,
    required this.errorTitle,
  });

  final ConnectFlowState flow;
  final String busyTitle;
  final String errorTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (flow.busy) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacingTokens.md),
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
              title: busyTitle,
            ),
          ],
        ),
      );
    }
    final error = flow.requestError;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacingTokens.md),
        child: AppSegmentedList(
          children: [
            AppListItem(
              leading: const AppListLeading.tonalIcon(
                Icons.error_outline,
                tone: AppIconTone.error,
              ),
              title: errorTitle,
              subtitle: error is InstanceError
                  ? instanceErrorText(l10n, error)
                  : l10n.connectErrorUnexpected,
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
