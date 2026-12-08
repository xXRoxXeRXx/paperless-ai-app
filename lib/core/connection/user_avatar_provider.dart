import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cache/app_cache.dart';
import '../capabilities/capabilities.dart';
import 'connection_controller.dart';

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
  final avatar = capabilities.user?.avatarUrl;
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
