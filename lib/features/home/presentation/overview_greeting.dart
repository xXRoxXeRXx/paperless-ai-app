import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The head of the Overview: today's date, muted, above a greeting for the
/// time of day that names the user when the API Key has a username (from
/// the [Capabilities]).
class OverviewGreeting extends ConsumerWidget {
  const OverviewGreeting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final now = ref.watch(nowProvider)();
    final username = ref.watch(capabilitiesProvider).value?.username;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat.MMMMEEEEd(locale).format(now),
          style: textTheme.bodyMedium?.copyWith(color: context.ink.muted),
        ),
        const SizedBox(height: AppSpacingTokens.xxs),
        Text(
          _greeting(l10n, now.hour, username),
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: AppTypeTokens.emphasis,
          ),
        ),
      ],
    );
  }
}

/// Good morning from 5 am, good afternoon from noon, good evening from
/// 6 pm; with ", [username]" when there is one.
String _greeting(AppLocalizations l10n, int hour, String? username) {
  final name = (username != null && username.isNotEmpty) ? username : null;
  if (hour >= 5 && hour < 12) {
    return name == null
        ? l10n.homeGreetingMorning
        : l10n.homeGreetingMorningName(name);
  }
  if (hour >= 12 && hour < 18) {
    return name == null
        ? l10n.homeGreetingAfternoon
        : l10n.homeGreetingAfternoonName(name);
  }
  return name == null
      ? l10n.homeGreetingEvening
      : l10n.homeGreetingEveningName(name);
}
