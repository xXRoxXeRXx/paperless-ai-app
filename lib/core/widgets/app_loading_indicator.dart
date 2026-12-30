import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../theme/app_tokens.dart';

enum _Kind { plain, leading, contained }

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
  const AppLoadingIndicator({super.key})
    : value = null,
      label = null,
      _kind = _Kind.plain;

  /// Leading a list row, in the place of its 40dp tonal icon. The row's
  /// title says what it waits for, so the indicator has no label.
  const AppLoadingIndicator.leading({super.key})
    : value = null,
      label = null,
      _kind = _Kind.leading;

  /// On a round container, so it stands out from the content below it, as in
  /// pull to refresh (`AppRefresh`): `onPrimaryContainer` on
  /// `primaryContainer`, flat. With a [value] from 0 to 1 the shape follows
  /// it instead of moving on its own.
  const AppLoadingIndicator.contained({
    super.key,
    this.value,
    required String this.label,
  }) : _kind = _Kind.contained;

  final double? value;
  final String? label;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: !MediaQuery.disableAnimationsOf(context),
    child: switch (_kind) {
      _Kind.plain => LoadingIndicator(
        semanticsLabel: AppLocalizations.of(context).loadingIndicatorLabel,
      ),
      _Kind.leading => const SizedBox.square(
        dimension: AppSizeTokens.tonalIcon,
        child: Padding(
          padding: EdgeInsets.all(AppSpacingTokens.sm),
          child: LoadingIndicator(),
        ),
      ),
      _Kind.contained => LoadingIndicator.contained(
        value: value,
        semanticsLabel: label,
      ),
    },
  );
}
