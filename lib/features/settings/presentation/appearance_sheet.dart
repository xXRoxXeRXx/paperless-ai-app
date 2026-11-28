import 'package:material_ui/material_ui.dart';

import '../../../core/theme/accent_picker.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// App bar action that opens the [showAppearanceSheet], for screens that
/// offer a quick look change without leaving them (the Start screen).
class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});

  @override
  Widget build(BuildContext context) => AppIconButton(
    icon: Icons.palette_outlined,
    tooltip: AppLocalizations.of(context).themeSectionTitle,
    onPressed: () => showAppearanceSheet(context),
  );
}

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
            const AppearanceControls(),
          ],
        ),
      );
    },
  );
}

/// Theme mode and the five accent swatches: the appearance choices of
/// the [showAppearanceSheet]. Choices apply and persist at once.
class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      ThemeModeSelector(),
      SizedBox(height: AppSpacingTokens.lg),
      AccentPicker(),
    ],
  );
}
