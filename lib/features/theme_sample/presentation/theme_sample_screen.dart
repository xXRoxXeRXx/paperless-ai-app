import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_navigation_bar.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shows the shared widgets (buttons, cards, list items, navigation bar)
/// in the current theme, so light and dark mode can be checked. Built only
/// from the wrappers in `lib/core/widgets/`.
class ThemeSampleScreen extends StatefulWidget {
  const ThemeSampleScreen({super.key});

  @override
  State<ThemeSampleScreen> createState() => _ThemeSampleScreenState();
}

class _ThemeSampleScreenState extends State<ThemeSampleScreen> {
  var _destination = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(
        top: AppSpacingTokens.lg,
        bottom: AppSpacingTokens.sm,
      ),
      child: Text(text, style: theme.textTheme.titleLarge),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.themeSampleTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            const ThemeModeSelector(),
            heading(l10n.themeSampleButtons),
            Wrap(
              spacing: AppSpacingTokens.sm,
              runSpacing: AppSpacingTokens.sm,
              children: [
                AppButton(label: l10n.themeSampleFilled, onPressed: () {}),
                AppButton(
                  label: l10n.themeSampleTonal,
                  style: AppButtonStyle.tonal,
                  onPressed: () {},
                ),
                AppButton(
                  label: l10n.themeSampleOutlined,
                  style: AppButtonStyle.outlined,
                  onPressed: () {},
                ),
                AppButton(
                  label: l10n.themeSampleText,
                  style: AppButtonStyle.text,
                  onPressed: () {},
                ),
              ],
            ),
            heading(l10n.themeSampleCards),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.themeSampleCardTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacingTokens.sm),
                  Text(l10n.themeSampleCardBody),
                ],
              ),
            ),
            heading(l10n.themeSampleListItems),
            AppCard(
              padded: false,
              child: Column(
                children: [
                  for (var n = 1; n <= 2; n++)
                    AppListItem(
                      leadingIcon: Icons.description_outlined,
                      title: l10n.themeSampleListItem(n),
                      subtitle: l10n.themeSampleListItemSubtitle,
                      trailingIcon: Icons.chevron_right,
                      onTap: () {},
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: _destination,
        onSelected: (index) => setState(() => _destination = index),
        destinations: [
          AppNavigationDestination(
            label: l10n.themeSampleNavHome,
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
          ),
          AppNavigationDestination(
            label: l10n.themeSampleNavSearch,
            icon: Icons.search,
          ),
          AppNavigationDestination(
            label: l10n.themeSampleNavSettings,
            icon: Icons.settings_outlined,
            selectedIcon: Icons.settings,
          ),
        ],
      ),
    );
  }
}
