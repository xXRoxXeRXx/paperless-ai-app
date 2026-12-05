import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../cache/app_cache.dart';
import '../capabilities/capabilities.dart';
import '../connection/connection_controller.dart';
import '../theme/app_tokens.dart';

const _avatarCacheKey = 'avatar';

/// Cached profile picture of the Account [accountId], from its local cache.
/// Shown for inactive Accounts in the Accounts list and while the active
/// Account's picture refreshes.
final cachedAccountAvatarProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
      (ref, accountId) => ref
          .watch(appCacheForAccountProvider(accountId))
          .read(_avatarCacheKey),
    );

/// The user's profile picture, fetched through the Instance client so the
/// API Key never reaches an image URL. Null when the user has none, the
/// Instance is older than 4.8 or loading it failed with no cached copy.
final userAvatarProvider = FutureProvider.autoDispose<Uint8List?>((ref) async {
  final accountId = ref.watch(activeAccountIdProvider);
  final cache = ref.watch(appCacheForAccountProvider(accountId));
  final client = ref.watch(instanceClientProvider);
  final Capabilities? capabilities;
  try {
    capabilities = await ref.watch(capabilitiesProvider.future);
  } on Object {
    return cache.read(_avatarCacheKey);
  }
  if (capabilities == null || client == null) return null;
  final avatar = capabilities.avatarUrl;
  if (avatar == null) {
    await cache.remove(_avatarCacheKey);
    if (ref.mounted) ref.invalidate(cachedAccountAvatarProvider(accountId));
    return null;
  }
  try {
    final file = await client.getBinary(
      avatar.path,
      query: avatar.queryParameters.isEmpty ? null : avatar.queryParameters,
    );
    await cache.write(_avatarCacheKey, file.bytes);
    if (ref.mounted) ref.invalidate(cachedAccountAvatarProvider(accountId));
    return file.bytes;
  } on Object {
    return cache.read(_avatarCacheKey);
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
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionControllerProvider).value;
    final accountId = ref.watch(activeAccountIdProvider);
    final caps = ref.watch(capabilitiesProvider);
    final live = ref.watch(userAvatarProvider);
    final cached = ref.watch(cachedAccountAvatarProvider(accountId)).value;
    final accountName = status is Connected ? status.account.userName : null;
    final name = caps.isLoading
        ? accountName
        : (caps.value?.userName ?? accountName);
    final bytes = live.isLoading ? cached : live.value;
    return AccountAvatarCircle(name: name, bytes: bytes, size: size);
  }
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
