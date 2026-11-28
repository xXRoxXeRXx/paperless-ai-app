import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The user's profile picture, fetched through the Instance client so the
/// API Key never reaches an image URL. Null when the user has none, the
/// Instance is older than 4.8 or loading it failed.
final userAvatarProvider = FutureProvider.autoDispose<Uint8List?>((ref) async {
  final url = ref.watch(capabilitiesProvider).value?.avatarUrl;
  final client = ref.watch(instanceClientProvider);
  if (url == null || client == null) return null;
  final uri = Uri.parse(url);
  try {
    final file = await client.getBinary(
      uri.path,
      query: uri.queryParameters.isEmpty ? null : uri.queryParameters,
    );
    return file.bytes;
  } on Object {
    return null;
  }
}, retry: (_, _) => null);

/// Up to two initials for [name]: the first letters of its first and last
/// word, upper case ("Anna Schmidt" → "AS", "anna" → "A"); empty for a
/// blank name.
String userInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return '';
  String first(String word) => String.fromCharCode(word.runes.first);
  final letters = words.length == 1
      ? first(words.first)
      : first(words.first) + first(words.last);
  return letters.toUpperCase();
}

/// The user's profile picture as a small circle at the end of the app bar;
/// tapping it opens Settings. Without a picture (also while it loads) the
/// initials of the display name, or else the username, on the primary
/// container colour; a person icon when the API Key has no user so Settings
/// stays reachable.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final bytes = ref.watch(userAvatarProvider).value;
    final name = ref.watch(capabilitiesProvider).value?.userName;
    final initials = name == null ? '' : userInitials(name);
    final avatar = CircleAvatar(
      radius: AppSizeTokens.avatar / 2,
      backgroundColor: bytes == null
          ? colors.primaryContainer
          : colors.surfaceContainerHigh,
      foregroundColor: colors.onPrimaryContainer,
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      child: bytes != null
          ? null
          : initials.isNotEmpty
          ? Text(
              initials,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: colors.onPrimaryContainer,
              ),
            )
          : Icon(
              Icons.person_outline,
              size: AppSizeTokens.iconSmall,
              color: colors.onPrimaryContainer,
            ),
    );
    return AppIconButton.widget(
      tooltip: l10n.settingsTitle,
      onPressed: () => context.push(AppRoutes.settings),
      icon: ExcludeSemantics(child: avatar),
    );
  }
}
