import 'package:material_ui/material_ui.dart';

import '../../../core/theme/accent_picker.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/theme_mode_selector.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_navigation_bar.dart';
import '../../../core/widgets/app_pill.dart';
import '../../../core/widgets/app_section_heading.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shows the brand and the shared widgets (accent picker, buttons, cards in
/// every tone, list items, pills, navigation bar) in the current theme and
/// accent, so light and dark mode and all accents can be checked. Built only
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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.themeSampleTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacingTokens.lg),
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppWordmark(version: _sampleVersion),
            ),
            const SizedBox(height: AppSpacingTokens.md),
            const ThemeModeSelector(),
            const SizedBox(height: AppSpacingTokens.md),
            const AccentPicker(),
            AppSectionHeading(l10n.themeSampleButtons),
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
            AppSectionHeading(l10n.themeSampleCards),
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
            const SizedBox(height: AppSpacingTokens.sm),
            AppCard(
              tone: AppCardTone.hero,
              child: _CardText(
                title: l10n.themeSampleHeroCardTitle,
                body: l10n.themeSampleHeroCardBody,
              ),
            ),
            const SizedBox(height: AppSpacingTokens.sm),
            AppCard(
              tone: AppCardTone.error,
              child: _CardText(
                title: l10n.themeSampleErrorCardTitle,
                body: l10n.themeSampleCardBody,
              ),
            ),
            AppSectionHeading(l10n.themeSampleListItems),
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
            AppSectionHeading(l10n.themeSamplePills),
            Wrap(
              spacing: AppSpacingTokens.sm,
              runSpacing: AppSpacingTokens.sm,
              children: [
                const AppPill(label: 'v$_sampleVersion', monospace: true),
                AppPill(
                  label: l10n.themeSamplePillAccent,
                  icon: Icons.auto_awesome,
                  tone: AppPillTone.accent,
                ),
                AppPill(
                  label: l10n.themeSamplePillSuccess,
                  tone: AppPillTone.success,
                ),
                AppPill(
                  label: l10n.themeSamplePillWarning,
                  tone: AppPillTone.warning,
                ),
                AppPill(
                  label: l10n.themeSamplePillDanger,
                  tone: AppPillTone.danger,
                ),
              ],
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

/// A version number to show the wordmark and the monospace pill with.
const _sampleVersion = '0.1.0';

class _CardText extends StatelessWidget {
  const _CardText({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpacingTokens.sm),
      Text(body),
    ],
  );
}
