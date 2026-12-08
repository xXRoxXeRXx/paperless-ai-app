import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// The 40dp check avatar on `primary` that replaces a row's leading image
/// when picked in multi-select (`docs/design.md`, Lists).
///
/// Sits centred inside a [boxSize] square (default [AppListTokens.leadingImage])
/// so swapping a thumbnail for the check avatar does not shift the row's text.
class AppSelectionCheckAvatar extends StatelessWidget {
  const AppSelectionCheckAvatar({
    super.key,
    this.boxSize = AppListTokens.leadingImage,
  });

  final double? boxSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatar = CircleAvatar(
      radius: AppListTokens.leadingAvatar / 2,
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      child: const Icon(Icons.check),
    );
    if (boxSize == null) return avatar;
    return SizedBox.square(
      dimension: boxSize,
      child: Center(child: avatar),
    );
  }
}
