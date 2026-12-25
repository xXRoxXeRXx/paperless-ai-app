import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../background/app_locks.dart';
import '../background/watched_folder_schedule.dart';
import '../cache/app_cache.dart';
import '../chat_history/chat_history_store.dart';
import '../clock/now.dart';
import '../credentials/credential_store.dart';
import '../credentials/credentials.dart';
import '../instance/instance_auth.dart';
import '../instance/instance_client.dart';
import '../instance/instance_client_factory.dart';
import '../instance/instance_connection.dart';
import '../instance/instance_error.dart';
import '../instance/paperless_ngx_auth.dart';
import '../instance/paperless_ngx_client.dart';
import '../instance/scope_probe.dart';
import '../instance/session_info.dart';
import '../install/install_marker.dart';
import '../logging/app_log.dart';
import '../page_edits/pending_page_edits_store.dart';
import '../pinned_documents/pinned_documents_store.dart';
import '../search_history/search_history_store.dart';
import '../share/share_service.dart';
import '../upload/account_data_guard.dart';
import '../upload/upload_library_store.dart';
import '../upload/upload_queue_store.dart';
import '../upload/upload_staging_store.dart';
import '../upload/watched_folder_store.dart';

/// Whether the app is connected to an Instance.
sealed class ConnectionStatus {
  const ConnectionStatus();
}

final class Disconnected extends ConnectionStatus {
  const Disconnected();
}

final class Connected extends ConnectionStatus {
  const Connected({
    required this.account,
    this.accounts = const [],
    this.session,
  });

  /// The active Account: the app works with its Instance and API Key.
  final Account account;

  /// Every Account on the device, the active one included, in the order
  /// they were added. The user of an Account other than the active one is
  /// as last seen.
  final List<Account> accounts;

  /// The session read during the connection check. Null after an app
  /// start or an Account switch, which connect without a network call.
  final SessionInfo? session;

  Credentials get credentials => account.credentials;
}

/// Owns the connection: restores the active Account on start, runs the
/// connection check, keeps the Accounts, switches between them, and signs
/// out of them.
class ConnectionController extends AsyncNotifier<ConnectionStatus> {
  /// The Accounts as last stored.
  AccountList _accounts = AccountList.empty;

  CredentialStore get _store => ref.read(credentialStoreProvider);

  @override
  Future<ConnectionStatus> build() async {
    await _wipeLeftoversFromEarlierInstall();
    final stored = await _store.read();
    final active = stored.active ?? stored.accounts.firstOrNull;
    if (active == null) {
      _accounts = AccountList.empty;
      return const Disconnected();
    }
    _accounts = AccountList(accounts: stored.accounts, activeId: active.id);
    return Connected(account: active, accounts: _accounts.accounts);
  }

  /// Deletes what the device keeps for the Account [accountId]: cached
  /// files, chat history, pinned Documents, Recent Searches, its upload
  /// Library, the page edits still followed, the uploads kept for the next
  /// start, and its Watched Folders
  /// with their upload record and path cache.
  ///
  /// The Account must no longer be among the stored Accounts, nor among
  /// those of [state]: a background run or an `AccountWork` still at work on
  /// it then writes nothing back once its data is deleted (see
  /// [AccountDataGuard]).
  Future<void> _clearAccountData(String accountId) async {
    final lock = accountDataLock(accountId);
    // First what only the app writes: that does not wait for a background
    // run, so it is gone even if the app is closed meanwhile.
    await ref.read(appDataLocksProvider).hold(lock, () async {
      await ref.read(appCacheForAccountProvider(accountId)).clear();
      await ref.read(chatHistoryStoreForAccountProvider(accountId)).clear();
      await ref.read(pinnedDocumentsStoreForAccountProvider(accountId)).clear();
      await ref.read(searchHistoryStoreForAccountProvider(accountId)).clear();
      await ref.read(uploadLibraryStoreForAccountProvider(accountId)).clear();
      await ref
          .read(pendingPageEditsStoreForAccountProvider(accountId))
          .clear();
    });
    try {
      await ref
          .read(appLocksProvider)
          .hold(lock, () => _clearUploadData(accountId));
    } on AppLockUnavailable {
      // The device storage may be full. Nobody holds the lock, and a
      // background run cannot write without it either.
      await _clearUploadData(accountId);
    }
  }

  /// Deletes what the background run writes too: the Account [accountId]'s
  /// upload queue, staged files and Watched Folders.
  Future<void> _clearUploadData(String accountId) async {
    await ref.read(uploadQueueStoreForAccountProvider(accountId)).clear();
    await ref.read(uploadStagingStoreForAccountProvider(accountId)).clear();
    await _clearWatchedFolders(accountId);
  }

  /// Deletes the Account [accountId]'s Watched Folders and gives up the
  /// access to each folder no other Account on the device still watches.
  Future<void> _clearWatchedFolders(String accountId) async {
    final store = ref.read(watchedFolderStoreForAccountProvider(accountId));
    final uris = {for (final f in (await store.read()).folders) f.uri};
    await store.clear();
    for (final uri in uris) {
      await ref.read(releaseUnwatchedFolderProvider)(uri);
    }
    if (uris.isNotEmpty) await ref.read(updateWatchedFolderScheduleProvider)();
  }

  /// Deletes every Account and all local data, so reinstalls and signing
  /// out of the last Account wipe the exact same data.
  Future<void> _clearAllLocalData(Iterable<String> accountIds) async {
    // First, so a background run writes nothing back (see
    // [_clearAccountData]).
    await _store.clear();
    for (final id in {Account.legacyId, ...accountIds}) {
      await _clearAccountData(id);
    }
    await ref.read(shareServiceProvider).clear();
    await ref.read(appLoggerProvider).clear();
    _accounts = AccountList.empty;
  }

  /// On the first launch after an install, deletes local Instance data that
  /// an earlier install left behind (the iOS Keychain survives an uninstall),
  /// so a reinstall never reconnects silently.
  Future<void> _wipeLeftoversFromEarlierInstall() async {
    final marker = ref.read(installMarkerProvider);
    if (await marker.hasLaunched()) return;
    final leftovers = await _store.read();
    await _clearAllLocalData([for (final a in leftovers.accounts) a.id]);
    await marker.markLaunched();
  }

  InstanceClientFactory get _clients => ref.read(instanceClientFactoryProvider);

  /// Runs [run] with [client] and closes it.
  Future<T> _withClient<T>(
    InstanceClient client,
    Future<T> Function(InstanceClient client) run,
  ) async {
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  /// [_withClient] for a Paperless-ngx client.
  Future<T> _withNgxClient<T>(
    PaperlessNgxClient client,
    Future<T> Function(PaperlessNgxClient client) run,
  ) async {
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  /// Checks that the Instance reached with [settings] is a supported one,
  /// without authenticating, and tells which Instance Type it is: a set-up
  /// Paperless-AI Instance answers `/api/session`; when nothing there
  /// does, a Paperless-ngx Instance is recognised by its token endpoint.
  ///
  /// Throws an [InstanceError] otherwise: [UnsupportedVersionError] or
  /// [UnsupportedPaperlessNgxVersionError] for a too old Instance, and the
  /// error of the Paperless-AI check (usually [NotPaperlessAiError]) for
  /// anything else, such as a proxy login page. Does not change connection
  /// state or store credentials.
  Future<InstanceType> checkInstance(ConnectionSettings settings) async {
    try {
      await _withClient(
        _clients.paperlessAiAt(settings),
        (client) => InstanceAuth(client).fetchReachableSession(),
      );
      return InstanceType.paperlessAi;
    } on NotPaperlessAiError {
      final ngx = await _withNgxClient(
        _clients.paperlessNgxAt(settings),
        (client) => PaperlessNgxAuth(client).isPaperlessNgx(),
      );
      if (ngx) return InstanceType.paperlessNgx;
      rethrow;
    }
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
  /// keeps [credentials] as an Account and makes it the active one.
  ///
  /// The check on Paperless-AI: [InstanceAuth.fetchUsableSession] passes
  /// and the key may read Documents. On Paperless-ngx: the Instance names
  /// the user behind the API Token. Throws an [InstanceError] otherwise;
  /// nothing is stored then, and an API Key the app was just issued is
  /// revoked again, best-effort. A pasted API Key and a Paperless-ngx API
  /// Token never are (see [Credentials.revocable]).
  Future<void> connect(Credentials credentials) async {
    final previous = switch (state.value) {
      Connected(:final account) => account.id,
      _ => null,
    };
    if (credentials.instanceType == InstanceType.paperlessNgx) {
      return _connectPaperlessNgx(credentials, previous);
    }
    final (session, account, replaced) = await _withClient(
      _clients.paperlessAi(credentials),
      (client) async {
        try {
          final session = await InstanceAuth(client).fetchUsableSession();
          await ScopeProbe(client).checkReadAccess();
          final (account, replaced) = await _keep(credentials, session.user);
          return (session, account, replaced);
        } on Object {
          if (credentials.revocable) {
            await _signOutBestEffort(client);
          }
          rethrow;
        }
      },
    );

    // Signing in again as the same user leaves the earlier key unused;
    // a pasted one may still be in use elsewhere.
    if (replaced != null &&
        replaced.revocable &&
        replaced.apiKey != credentials.apiKey) {
      await _withClient(_clients.paperlessAi(replaced), _signOutBestEffort);
    }

    if (account.id != previous) {
      // Files handed to other apps belong to the Account left.
      await ref.read(shareServiceProvider).clear();
    }
    state = AsyncData(
      Connected(
        account: account,
        accounts: _accounts.accounts,
        session: session,
      ),
    );
    await ref
        .read(appLoggerProvider)
        .info(
          'connection',
          'Connected to Instance (Paperless-AI ${session.version})',
        );
  }

  /// [connect] for a Paperless-ngx Instance. Nothing is revoked on the
  /// way: Paperless-ngx has no endpoint for it, and the API Token is the
  /// one the user's other clients use as well.
  Future<void> _connectPaperlessNgx(
    Credentials credentials,
    String? previous,
  ) async {
    final user = await _withNgxClient(
      _clients.paperlessNgx(credentials),
      (client) => PaperlessNgxAuth(client).fetchUser(),
    );
    final (account, _) = await _keep(credentials, user);
    if (account.id != previous) {
      // Files handed to other apps belong to the Account left.
      await ref.read(shareServiceProvider).clear();
    }
    state = AsyncData(
      Connected(account: account, accounts: _accounts.accounts),
    );
    await ref
        .read(appLoggerProvider)
        .info('connection', 'Connected to Instance (Paperless-ngx)');
  }

  /// Stores [credentials] of [user] as the active Account: a new one, or
  /// the one of the same user at the same Instance, whose earlier
  /// credentials it returns as well.
  Future<(Account, Credentials?)> _keep(
    Credentials credentials,
    SessionUser? user,
  ) async {
    final existing = _accounts.accounts
        .where((a) => a.isSameUser(credentials.url, user?.username))
        .firstOrNull;
    final account =
        (existing ?? Account(id: _newAccountId(), credentials: credentials))
            .withSession(
              credentials,
              username: user?.username,
              displayName: user?.displayName,
            );
    final accounts = AccountList(
      accounts: [
        for (final a in _accounts.accounts) a.id == account.id ? account : a,
        if (existing == null) account,
      ],
      activeId: account.id,
    );
    await _store.write(accounts);
    _accounts = accounts;
    return (account, existing?.credentials);
  }

  String _newAccountId() {
    while (true) {
      final id = Account.newId();
      if (_accounts.byId(id) == null) return id;
    }
  }

  /// Makes the Account [accountId] the active one, without a network call,
  /// as on an app start. Does nothing when it is already active or unknown.
  Future<void> switchAccount(String accountId) async {
    final account = _accounts.byId(accountId);
    if (account == null || state.value is! Connected) return;
    if ((state.value! as Connected).account.id == accountId) return;
    await _activate(account, _accounts.accounts);
    await ref.read(appLoggerProvider).info('connection', 'Switched Account');
  }

  Future<void> _activate(Account account, List<Account> accounts) async {
    _accounts = AccountList(accounts: accounts, activeId: account.id);
    await _store.write(_accounts);
    // Files handed to other apps belong to the Account left.
    await ref.read(shareServiceProvider).clear();
    // A user remembered meanwhile is in [_accounts], not in [accounts].
    state = AsyncData(
      Connected(
        account: _accounts.byId(account.id) ?? account,
        accounts: _accounts.accounts,
      ),
    );
  }

  /// Keeps the user an Instance reported for the Account [accountId], so
  /// the Account can be named while another one is active. A changed user
  /// reaches [Connected.accounts] (and [Connected.account]) at once; the
  /// credentials stay the same, so the Instance client is kept. [hasChat]
  /// is kept with it when given; see [Account.hasChat].
  Future<void> rememberUser(
    String accountId,
    SessionUser? user, {
    bool? hasChat,
  }) async {
    final account = _accounts.byId(accountId);
    if (account == null) return;
    if (account.username == user?.username &&
        account.displayName == user?.displayName &&
        (hasChat == null || account.hasChat == hasChat)) {
      return;
    }
    final updated = account.withSession(
      account.credentials,
      username: user?.username,
      displayName: user?.displayName,
      hasChat: hasChat,
    );
    _accounts = AccountList(
      accounts: [
        for (final a in _accounts.accounts) a.id == accountId ? updated : a,
      ],
      activeId: _accounts.activeId,
    );
    await _store.write(_accounts);
    if (state case AsyncData(value: final Connected status)) {
      state = AsyncData(
        Connected(
          account: _accounts.byId(status.account.id) ?? status.account,
          accounts: _accounts.accounts,
          session: status.session,
        ),
      );
    }
  }

  /// Signs out of the active Account: best-effort revokes its API Key on
  /// a Paperless-AI Instance when the app was issued it (a pasted API Key
  /// and a Paperless-ngx API Token are left as they are),
  /// then deletes it with its cached data, chat history and the uploads
  /// kept for the next start. Continues with the next Account
  /// on the device; signing out of the last one also deletes the app logs
  /// and disconnects.
  Future<void> disconnect() async {
    final status = state.value;
    if (status is Connected) {
      if (status.credentials.revocable) {
        await _withClient(
          _clients.paperlessAi(status.credentials),
          _signOutBestEffort,
        );
      }
      final remaining = [
        for (final a in _accounts.accounts)
          if (a.id != status.account.id) a,
      ];
      if (remaining.isNotEmpty) {
        // Continue first, so nothing of the signed-out Account (such as its
        // upload queue) still writes to its data once that is cleared.
        await _activate(remaining.first, remaining);
        await _clearAccountData(status.account.id);
        await ref
            .read(appLoggerProvider)
            .info('connection', 'Signed out of an Account');
        return;
      }
    }
    // Disconnect first, so nothing of the signed-out Account (such as its
    // upload queue) still writes to its data once that is cleared.
    state = const AsyncData(Disconnected());
    await _clearAllLocalData([if (status is Connected) status.account.id]);
  }
}

final connectionControllerProvider =
    AsyncNotifierProvider<ConnectionController, ConnectionStatus>(
      ConnectionController.new,
    );

/// The id of the active Account, which names its local data. The legacy
/// id while disconnected.
final activeAccountIdProvider = Provider<String>((ref) {
  final status = ref.watch(connectionControllerProvider).value;
  return status is Connected ? status.account.id : Account.legacyId;
});

/// The URL of the connected Instance, for display. Null while
/// disconnected.
final connectedInstanceUrlProvider = Provider<String?>((ref) {
  final status = ref.watch(connectionControllerProvider).value;
  return status is Connected ? status.credentials.url.toString() : null;
});

/// Logs each failed Instance request: what failed and the error's type,
/// never a header, body or secret. For [InstanceClientFactory.onError].
void Function(String method, String path, InstanceError error)
instanceErrorLogger(AppLogger logger) => (method, path, error) {
  final level = switch (error) {
    InternalError() ||
    UnreachableError() ||
    CertificateError() ||
    TimeoutError() => AppLogLevel.error,
    _ => AppLogLevel.warning,
  };
  final cause = switch (error) {
    UnreachableError(:final cause) || CertificateError(:final cause) => cause,
    _ => null,
  };
  logger.log(
    level,
    'instance',
    '$method $path failed (${error.runtimeType})',
    detail: cause,
  );
};

/// The credentials of the active Account, or null when disconnected.
/// Changes when the active Account (or its secret) changes, not when only
/// its user does.
///
/// Watch it to start over whenever the connection changes, whatever the
/// Instance Type; the connection below follows it.
final connectedCredentialsProvider = Provider<Credentials?>(
  (ref) => ref.watch(
    connectionControllerProvider.select(
      (connection) => switch (connection.value) {
        Connected(:final credentials) => credentials,
        _ => null,
      },
    ),
  ),
);

/// Builds the Instance client for any stored Account, the active one or
/// not. The current connection below comes from it too.
final instanceClientFactoryProvider = Provider<InstanceClientFactory>(
  (ref) => InstanceClientFactory(
    httpAdapters: ref.watch(instanceHttpAdapterFactoryProvider),
    onError: instanceErrorLogger(ref.watch(appLoggerProvider)),
    now: ref.watch(nowProvider),
  ),
);

/// The connection to the active Account's Instance, with the client of its
/// Instance Type; null when disconnected. Rebuilt (and the old client
/// closed) when the credentials change. Feature code talks to the Instance
/// only through this, or through [instanceClientProvider] for what only
/// Paperless-AI has.
final instanceConnectionProvider = Provider<InstanceConnection?>((ref) {
  final credentials = ref.watch(connectedCredentialsProvider);
  if (credentials == null) return null;
  final connection = ref
      .watch(instanceClientFactoryProvider)
      .connect(credentials);
  ref.onDispose(connection.close);
  return connection;
});

/// The Paperless-AI client of [instanceConnectionProvider], for functions
/// only Paperless-AI has, such as the Calendar; null when disconnected or
/// when the active Account is not a Paperless-AI Instance.
final instanceClientProvider = Provider<InstanceClient?>(
  (ref) => switch (ref.watch(instanceConnectionProvider)) {
    PaperlessAiConnection(:final client) => client,
    PaperlessNgxConnection() || null => null,
  },
);
