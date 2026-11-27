import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_segmented_list.dart';

/// Row [index] of a lazily built Document list of [count] rows, on its
/// own segment of a Material 3 segmented list: rounded at the list's ends,
/// a hairline gap below.
Widget documentListSegment({
  required int index,
  required int count,
  required Widget child,
}) => Padding(
  padding: const EdgeInsets.only(bottom: AppSpacingTokens.xxs),
  child: AppListSegment(
    first: index == 0,
    last: index == count - 1,
    child: child,
  ),
);

/// The gutter around a segmented Document list, matching the Overview's.
const documentListPadding = EdgeInsets.symmetric(
  horizontal: AppSpacingTokens.md,
);
