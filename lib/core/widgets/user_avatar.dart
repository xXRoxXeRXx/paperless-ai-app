import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../capabilities/capabilities.dart';
import '../connection/connection_controller.dart';
import '../connection/user_avatar_provider.dart';
import '../theme/app_tokens.dart';
import 'cover_image.dart';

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
  const UserAvatarCircle({
    super.key,
    this.size = AppSizeTokens.avatar,
    this.ringed = false,
  });

  final double size;

  /// Puts a ring in the accent colour around the picture, inside [size].
  final bool ringed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionControllerProvider).value;
    final accountId = ref.watch(activeAccountIdProvider);
    final caps = ref.watch(capabilitiesProvider);
    final live = ref.watch(userAvatarProvider);
    final cached = ref.watch(cachedAccountAvatarProvider(accountId)).value;
    final accountName = status is Connected ? status.account.userName : null;
    final name = caps.current?.userName ?? accountName;
    final bytes = live.isLoading ? cached : live.value;
    if (!ringed) {
      return AccountAvatarCircle(name: name, bytes: bytes, size: size);
    }
    const inset = AppSizeTokens.avatarRing + AppSizeTokens.avatarRingGap;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.primary,
          width: AppSizeTokens.avatarRing,
        ),
      ),
      child: AccountAvatarCircle(
        name: name,
        bytes: bytes,
        size: size - 2 * inset,
      ),
    );
  }
}

/// Circular picture of a user at [size] dp: [bytes] when given, or else
/// the initials of [name] on `primaryContainer`, or a person icon without
/// a name. The picture is decoded at the size it is shown at, not at its
/// full resolution.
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
        : size >= AppSizeTokens.avatar
        ? theme.textTheme.labelLarge
        : theme.textTheme.labelMedium;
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
      backgroundImage: bytes == null
          ? null
          : coverMemoryImage(
              bytes,
              Size.square(size) * MediaQuery.devicePixelRatioOf(context),
            ),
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
