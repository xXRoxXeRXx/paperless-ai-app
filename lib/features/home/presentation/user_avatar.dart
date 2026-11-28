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

/// The user's profile picture as a small circle, for the end of an app
/// bar; nothing while it loads or when there is none. Decorative: the
/// greeting below already names the user.
class UserAvatar extends ConsumerWidget {
  const UserAvatar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(userAvatarProvider).value;
    if (bytes == null) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: AppSizeTokens.avatar / 2,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        backgroundImage: MemoryImage(bytes),
      ),
    );
  }
}
