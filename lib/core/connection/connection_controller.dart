import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cache/app_cache.dart';
import '../credentials/credential_store.dart';
import '../credentials/credentials.dart';
import '../instance/instance_client.dart';
import '../instance/instance_error.dart';
import '../instance/instance_version.dart';
import '../instance/session_info.dart';

/// Whether the app is connected to an Instance.
sealed class ConnectionStatus {
  const ConnectionStatus();
}

final class Disconnected extends ConnectionStatus {
  const Disconnected();
}

final class Connected extends ConnectionStatus {
  const Connected({required this.credentials, this.session});

  final Credentials credentials;

  /// The session read during the connection check. Null after an app
  /// start, which restores the connection without a network call.
  final SessionInfo? session;
}

/// Owns the connection: restores it on start, runs the connection check,
/// stores credentials, and disconnects.
class ConnectionController extends AsyncNotifier<ConnectionStatus> {
  @override
  Future<ConnectionStatus> build() async {
    final stored = await ref.read(credentialStoreProvider).read();
    return stored == null
        ? const Disconnected()
        : Connected(credentials: stored);
  }

  /// Runs the connection check against the Instance and, when it passes,
  /// stores [credentials] and switches to [Connected].
  ///
  /// The check: the Instance answers `/api/session` like Paperless-AI
  /// [minimumInstanceVersion] or newer, is set up, accepts the key, and the
  /// key may read Documents. Throws an [InstanceError] otherwise; nothing is
  /// stored then.
  Future<void> connect(Credentials credentials) async {
    final client = InstanceClient(
      url: credentials.url,
      apiKey: credentials.apiKey,
      httpAdapter: ref.read(instanceHttpAdapterProvider),
    );
    try {
      final session = await client.fetchSession();
      if (!isSupportedVersion(session.version)) {
        throw UnsupportedVersionError(
          found: session.version,
          minimum: minimumInstanceVersion,
        );
      }
      if (session.setupRequired || session.archive == null) {
        throw const InstanceNotSetUpError();
      }
      if (!session.authenticated) throw const UnauthorizedError();
      await client.checkReadAccess();

      await ref.read(credentialStoreProvider).write(credentials);
      state = AsyncData(Connected(credentials: credentials, session: session));
    } finally {
      client.close();
    }
  }

  /// Deletes the stored credentials and every cached piece of data.
  Future<void> disconnect() async {
    await ref.read(credentialStoreProvider).clear();
    await ref.read(appCacheProvider).clear();
    state = const AsyncData(Disconnected());
  }
}

final connectionControllerProvider =
    AsyncNotifierProvider<ConnectionController, ConnectionStatus>(
      ConnectionController.new,
    );

/// The Instance client for the current connection, or null when
/// disconnected. Rebuilt (and the old one closed) when the connection
/// changes. Feature code talks to the Instance only through this.
final instanceClientProvider = Provider<InstanceClient?>((ref) {
  final status = ref.watch(connectionControllerProvider).value;
  if (status is! Connected) return null;
  final client = InstanceClient(
    url: status.credentials.url,
    apiKey: status.credentials.apiKey,
    httpAdapter: ref.watch(instanceHttpAdapterProvider),
  );
  ref.onDispose(client.close);
  return client;
});
