import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/theme/accent_picker.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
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

/// Shows theme mode, the five accent swatches and the way to the theme
/// preview in a bottom sheet. Choices apply and persist at once; the
/// preview link closes the sheet first.
Future<void> showAppearanceSheet(BuildContext context) {
  final router = GoRouter.of(context);
  return showAppBottomSheet(
    context,
    initialSize: 0.5,
    builder: (sheetContext, scroll) {
      final l10n = AppLocalizations.of(sheetContext);
      return ListView(
        controller: scroll,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.lg),
        children: [
          Text(
            l10n.themeSectionTitle,
            style: Theme.of(sheetContext).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacingTokens.md),
          const ThemeModeSelector(),
          const SizedBox(height: AppSpacingTokens.lg),
          const AccentPicker(),
          const SizedBox(height: AppSpacingTokens.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.themeSampleOpen,
              icon: Icons.visibility_outlined,
              style: AppButtonStyle.text,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                router.push(AppRoutes.themeSample);
              },
            ),
          ),
        ],
      );
    },
  );
}
