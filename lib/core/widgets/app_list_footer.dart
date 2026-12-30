import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_button.dart';
import 'app_loading_indicator.dart';

/// The last row of a paged list: the next page loading, or why it failed
/// with a retry. The full-area states are [AppStateView]'s; feature code
/// uses this for the end of a list instead of building its own.
class AppListFooter extends StatelessWidget {
  /// The next page is loading.
  const AppListFooter.loading({super.key})
    : message = null,
      actionLabel = null,
      onAction = null;

  /// Loading the next page failed: [message] and a retry.
  const AppListFooter.error({
    super.key,
    required String this.message,
    required String this.actionLabel,
    required VoidCallback this.onAction,
  });

  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacingTokens.lg),
    child: message == null
        ? const Center(child: AppLoadingIndicator())
        : Column(
            children: [
              Text(message!, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacingTokens.sm),
              AppButton(
                label: actionLabel!,
                icon: Icons.refresh,
                style: AppButtonStyle.text,
                onPressed: onAction,
              ),
            ],
          ),
  );
}
