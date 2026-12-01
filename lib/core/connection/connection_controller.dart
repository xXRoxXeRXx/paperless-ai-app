import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info/device_name.dart';
import '../cache/app_cache.dart';
import '../chat_history/chat_history_store.dart';
import '../credentials/credential_store.dart';
import '../credentials/credentials.dart';
import '../instance/instance_auth.dart';
import '../instance/instance_client.dart';
import '../instance/instance_error.dart';
import '../instance/instance_url.dart';
import '../instance/scope_probe.dart';
import '../instance/session_info.dart';
import '../install/install_marker.dart';
import '../logging/app_log.dart';
import '../share/share_service.dart';
import '../upload/upload_queue_store.dart';
import '../upload/upload_staging_store.dart';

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
    await _wipeLeftoversFromEarlierInstall();
    final stored = await ref.read(credentialStoreProvider).read();
    return stored == null
        ? const Disconnected()
        : Connected(credentials: stored);
  }

  /// Clears every local Instance store so reinstalls and disconnects wipe the
  /// exact same data.
  Future<void> _clearLocalData() async {
    await ref.read(credentialStoreProvider).clear();
    await ref.read(appCacheProvider).clear();
    await ref.read(shareServiceProvider).clear();
    await ref.read(chatHistoryStoreProvider).clear();
    await ref.read(uploadQueueStoreProvider).clear();
    await ref.read(uploadStagingStoreProvider).clear();
    await ref.read(appLoggerProvider).clear();
  }

  /// On the first launch after an install, deletes local Instance data that
  /// an earlier install left behind (the iOS Keychain survives an uninstall),
  /// so a reinstall never reconnects silently.
  Future<void> _wipeLeftoversFromEarlierInstall() async {
    final marker = ref.read(installMarkerProvider);
    if (await marker.hasLaunched()) return;
    await _clearLocalData();
    await marker.markLaunched();
  }

  Future<T> _withClient<T>(
    InstanceUrl url,
    Future<T> Function(InstanceClient client) run,
  ) async {
    final client = InstanceClient(
      url: url,
      httpAdapter: ref.read(instanceHttpAdapterProvider),
      onError: _instanceErrorLogger(ref.read(appLoggerProvider)),
    );
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  Future<T> _withCredentialsClient<T>(
    Credentials credentials,
    Future<T> Function(InstanceClient client) run,
  ) async {
    final client = InstanceClient.forCredentials(
      credentials,
      httpAdapter: ref.read(instanceHttpAdapterProvider),
      onError: _instanceErrorLogger(ref.read(appLoggerProvider)),
    );
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  /// Checks that [url] reaches a supported, set-up Paperless-AI Instance
  /// without authenticating. Throws an [InstanceError] otherwise; does not
  /// change connection state or store credentials.
  Future<SessionInfo> checkInstance(InstanceUrl url) => _withClient(
    url,
    (client) => InstanceAuth(client).fetchReachableSession(),
  );

  /// Signs in to [url] with [username] and [password] using this device's
  /// resolved name, then verifies the issued API Key, stores only [url] and
  /// the issued API Key, and switches to [Connected]. Never persists
  /// [password].
  Future<SignInResult> signIn({
    required InstanceUrl url,
    required String username,
    required String password,
  }) async {
    final deviceName = await ref.read(deviceNameProvider.future);
    final result = await _withClient(
      url,
      (client) => InstanceAuth(
        client,
      ).signIn(username: username, password: password, deviceName: deviceName),
    );
    if (result case SignInSuccess(:final apiKey)) {
      await _connect(
        Credentials(url: url, apiKey: apiKey),
        revokeOnFailure: true,
      );
    }
    return result;
  }

  /// Completes a two-factor sign-in challenge for [url] using the transient
  /// [ticket] and verification [code], then verifies the issued API Key,
  /// stores only [url] and the issued API Key, and switches to [Connected].
  /// Never persists [ticket] or [code].
  Future<void> verifyTwoFactor({
    required InstanceUrl url,
    required String ticket,
    required String code,
  }) async {
    final result = await _withClient(
      url,
      (client) =>
          InstanceAuth(client).verifyTwoFactor(ticket: ticket, code: code),
    );
    await _connect(
      Credentials(url: url, apiKey: result.apiKey),
      revokeOnFailure: true,
    );
  }

  Future<void> _signOutBestEffort(InstanceClient client) async {
    try {
      await InstanceAuth(client).signOut();
    } on Object catch (_) {
      // Best-effort Instance sign-out: never mask the original error or
      // block local disconnect.
    }
  }

  /// Runs the connection check against the Instance and, when it passes,
  /// stores [credentials] and switches to [Connected].
  ///
  /// The check: [InstanceAuth.fetchUsableSession] passes and the key may
  /// read Documents. Throws an [InstanceError] otherwise; nothing is
  /// stored then.
  Future<void> connect(Credentials credentials) =>
      _connect(credentials, revokeOnFailure: false);

  Future<void> _connect(
    Credentials credentials, {
    required bool revokeOnFailure,
  }) async {
    final session = await _withCredentialsClient(credentials, (client) async {
      try {
        final session = await InstanceAuth(client).fetchUsableSession();
        await ScopeProbe(client).checkReadAccess();
        await ref.read(credentialStoreProvider).write(credentials);
        return session;
      } on Object {
        if (revokeOnFailure) {
          await _signOutBestEffort(client);
        }
        rethrow;
      }
    });

    state = AsyncData(Connected(credentials: credentials, session: session));
    await ref
        .read(appLoggerProvider)
        .info(
          'connection',
          'Connected to Instance (Paperless-AI ${session.version})',
        );
  }

  /// Best-effort revokes the active API Key on the Instance, then deletes
  /// the stored credentials, every cached piece of data, all chat history
  /// and the uploads kept for the next start.
  Future<void> disconnect() async {
    final status = state.value;
    if (status is Connected) {
      await _withCredentialsClient(status.credentials, _signOutBestEffort);
    }
    await _clearLocalData();
    state = const AsyncData(Disconnected());
  }
}

final connectionControllerProvider =
    AsyncNotifierProvider<ConnectionController, ConnectionStatus>(
      ConnectionController.new,
    );

/// The URL of the connected Instance, for display. Null while
/// disconnected.
final connectedInstanceUrlProvider = Provider<String?>((ref) {
  final status = ref.watch(connectionControllerProvider).value;
  return status is Connected ? status.credentials.url.toString() : null;
});

void Function(String method, String path, InstanceError error)
_instanceErrorLogger(AppLogger logger) => (method, path, error) {
  final level = switch (error) {
    InternalError() ||
    UnreachableError() ||
    CertificateError() ||
    TimeoutError() => AppLogLevel.error,
    _ => AppLogLevel.warning,
  };
  logger.log(level, 'instance', '$method $path failed (${error.runtimeType})');
};

/// The Instance client for the current connection, or null when
/// disconnected. Rebuilt (and the old one closed) when the connection
/// changes. Feature code talks to the Instance only through this.
final instanceClientProvider = Provider<InstanceClient?>((ref) {
  final status = ref.watch(connectionControllerProvider).value;
  if (status is! Connected) return null;
  final logger = ref.watch(appLoggerProvider);
  final client = InstanceClient.forCredentials(
    status.credentials,
    httpAdapter: ref.watch(instanceHttpAdapterProvider),
    onError: _instanceErrorLogger(logger),
  );
  ref.onDispose(client.close);
  return client;
});
