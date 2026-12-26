import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/clock/now.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The head of the Overview: a greeting for the time of day that names the
/// user by their display name, or else their username, when the API Key has
/// a user (from the [Capabilities]).
class OverviewGreeting extends ConsumerWidget {
  const OverviewGreeting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final now = ref.watch(nowProvider)();
    final username = ref.watch(capabilitiesProvider).current?.userName;
    return Text(
      _greeting(l10n, now.hour, username),
      style: textTheme.headlineSmall?.copyWith(
        fontWeight: AppTypeTokens.strongEmphasis,
      ),
    );
  }
}

/// Good morning from 5 am, good afternoon from noon, good evening from
/// 6 pm; followed by the [username] when there is one.
String _greeting(AppLocalizations l10n, int hour, String? username) {
  final (plain, named) = switch (hour) {
    >= 5 && < 12 => (l10n.homeGreetingMorning, l10n.homeGreetingMorningName),
    >= 12 && < 18 => (
      l10n.homeGreetingAfternoon,
      l10n.homeGreetingAfternoonName,
    ),
    _ => (l10n.homeGreetingEvening, l10n.homeGreetingEveningName),
  };
  return (username == null || username.isEmpty) ? plain : named(username);
}
