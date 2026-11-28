import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/capabilities/capabilities.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/theme/app_tokens.dart';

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

/// The user's profile picture as a small circle, for the end of an app
/// bar. Without a picture (also while it loads) the initials of the
/// display name, or else the username, on the primary container colour;
/// nothing when the API Key has no user. Decorative: the greeting below
/// already names the user.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final bytes = ref.watch(userAvatarProvider).value;
    final name = ref.watch(capabilitiesProvider).value?.userName;
    final initials = name == null ? '' : userInitials(name);
    if (bytes == null && initials.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: AppSizeTokens.avatar / 2,
        backgroundColor: bytes == null
            ? colors.primaryContainer
            : colors.surfaceContainerHigh,
        foregroundColor: colors.onPrimaryContainer,
        backgroundImage: bytes == null ? null : MemoryImage(bytes),
        child: bytes == null
            ? Text(
                initials,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: colors.onPrimaryContainer),
              )
            : null,
      ),
    );
  }
}
