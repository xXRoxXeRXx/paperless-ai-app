import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../capabilities/capabilities.dart';
import '../connection/connection_controller.dart';
import '../theme/app_tokens.dart';

/// The user's profile picture, fetched through the Instance client so the
/// API Key never reaches an image URL. Null when the user has none, the
/// Instance is older than 4.8 or loading it failed.
final userAvatarProvider = FutureProvider.autoDispose<Uint8List?>((ref) async {
  final avatar = ref.watch(capabilitiesProvider).value?.avatarUrl;
  final client = ref.watch(instanceClientProvider);
  if (avatar == null || client == null) return null;
  try {
    final file = await client.getBinary(
      avatar.path,
      query: avatar.queryParameters.isEmpty ? null : avatar.queryParameters,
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

/// Circular profile picture of the connected user at [size] dp. Shows the
/// fetched image, or the initials of the display name / username on
/// `primaryContainer`, or a person icon when the key has no user.
class UserAvatarCircle extends ConsumerWidget {
  const UserAvatarCircle({super.key, this.size = AppSizeTokens.avatar});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AccountAvatarCircle(
    name: ref.watch(capabilitiesProvider).value?.userName,
    bytes: ref.watch(userAvatarProvider).value,
    size: size,
  );
}

/// Circular picture of a user at [size] dp: [bytes] when given, or else
/// the initials of [name] on `primaryContainer`, or a person icon without
/// a name.
class AccountAvatarCircle extends StatelessWidget {
  const AccountAvatarCircle({
    super.key,
    required this.name,
    this.bytes,
    this.size = AppSizeTokens.avatar,
  });

  final String? name;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bytes = this.bytes;
    final name = this.name;
    final initials = name == null ? '' : userInitials(name);
    final textStyle = size >= AppSizeTokens.fab
        ? theme.textTheme.titleLarge
        : size >= AppSizeTokens.tonalIcon
        ? theme.textTheme.titleSmall
        : theme.textTheme.labelLarge;
    final iconSize = size >= AppSizeTokens.fab
        ? AppSizeTokens.icon
        : size >= AppSizeTokens.tonalIcon
        ? AppSizeTokens.icon
        : AppSizeTokens.iconSmall;

    return CircleAvatar(
      radius: size / 2,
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
              style: textStyle?.copyWith(color: colors.onPrimaryContainer),
            )
          : Icon(
              Icons.person_outline,
              size: iconSize,
              color: colors.onPrimaryContainer,
            ),
    );
  }
}
