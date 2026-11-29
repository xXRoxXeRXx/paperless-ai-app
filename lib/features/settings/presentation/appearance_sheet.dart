import 'package:material_ui/material_ui.dart';

import '../../../core/theme/accent_picker.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shows theme mode and the five accent swatches in a compact bottom sheet.
/// Choices apply and persist at once.
Future<void> showAppearanceSheet(BuildContext context) {
  return showCompactAppBottomSheet(
    context,
    builder: (sheetContext) {
      final l10n = AppLocalizations.of(sheetContext);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.themeSectionTitle,
                style: Theme.of(sheetContext).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: AppSpacingTokens.md),
            const ThemeModeSelector(),
            const SizedBox(height: AppSpacingTokens.lg),
            const AccentPicker(),
          ],
        ),
      );
    },
  );
}
