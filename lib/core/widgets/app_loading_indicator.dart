import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_tokens.dart';

/// A short wait of unknown length: the Material 3 Expressive loading
/// indicator, a shape in `primary` that keeps morphing (Compose
/// `LoadingIndicatorTokens`: 38dp in a 48dp box, the package's defaults).
/// Feature code uses this wrapper, never Material's [LoadingIndicator]
/// directly.
///
/// The shape holds still when the device asks for less motion, which
/// [LoadingIndicator] does not do by itself.
class AppLoadingIndicator extends StatelessWidget {
  /// On its own, for a whole area or the end of a list. Screen readers hear
  /// that something is loading.
  const AppLoadingIndicator({super.key}) : _leading = false;

  /// Leading a list row, in the place of its 40dp tonal icon. The row's
  /// title says what it waits for, so the indicator has no label.
  const AppLoadingIndicator.leading({super.key}) : _leading = true;

  final bool _leading;

  @override
  Widget build(BuildContext context) {
    final indicator = TickerMode(
      enabled: !MediaQuery.disableAnimationsOf(context),
      child: LoadingIndicator(
        semanticsLabel: _leading
            ? null
            : AppLocalizations.of(context).loadingIndicatorLabel,
      ),
    );
    if (!_leading) return indicator;
    return SizedBox.square(
      dimension: AppSizeTokens.tonalIcon,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacingTokens.sm),
        child: indicator,
      ),
    );
  }
}
