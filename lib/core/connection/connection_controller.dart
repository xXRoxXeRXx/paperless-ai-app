import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_info/device_name.dart';
import '../cache/app_cache.dart';
import '../chat_history/chat_history_store.dart';
import '../clock/now.dart';
import '../credentials/credential_store.dart';
import '../credentials/credentials.dart';
import '../instance/instance_auth.dart';
import '../instance/instance_client.dart';
import '../instance/instance_error.dart';
import '../instance/instance_url.dart';
import '../instance/paperless_ngx_auth.dart';
import '../instance/paperless_ngx_client.dart';
import '../instance/paperless_ngx_sso.dart';
import '../instance/sso_browser.dart';
import '../instance/scope_probe.dart';
import '../instance/session_info.dart';
import '../install/install_marker.dart';
import '../logging/app_log.dart';
import '../pinned_documents/pinned_documents_store.dart';
import '../search_history/search_history_store.dart';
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
  /// files, chat history, pinned Documents, Recent Searches and the uploads
  /// kept for the next start.
  Future<void> _clearAccountData(String accountId) async {
    await ref.read(appCacheForAccountProvider(accountId)).clear();
    await ref.read(chatHistoryStoreForAccountProvider(accountId)).clear();
    await ref.read(pinnedDocumentsStoreForAccountProvider(accountId)).clear();
    await ref.read(searchHistoryStoreForAccountProvider(accountId)).clear();
    await ref.read(uploadQueueStoreForAccountProvider(accountId)).clear();
    await ref.read(uploadStagingStoreForAccountProvider(accountId)).clear();
  }

  /// Deletes every Account and all local data, so reinstalls and signing
  /// out of the last Account wipe the exact same data.
  Future<void> _clearAllLocalData(Iterable<String> accountIds) async {
    for (final id in {Account.legacyId, ...accountIds}) {
      await _clearAccountData(id);
    }
    await _store.clear();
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

  Future<T> _withClient<T>(
    InstanceUrl url,
    ProxyHeaders proxyHeaders,
    ClientCertificate? clientCertificate,
    Future<T> Function(InstanceClient client) run,
  ) async {
    final client = InstanceClient(
      url: url,
      proxyHeaders: proxyHeaders,
      httpAdapter: ref.read(instanceHttpAdapterFactoryProvider)(
        clientCertificate,
      ),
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
      httpAdapter: ref.read(instanceHttpAdapterFactoryProvider)(
        credentials.clientCertificate,
      ),
      onError: _instanceErrorLogger(ref.read(appLoggerProvider)),
    );
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  Future<T> _withNgxClient<T>(
    InstanceUrl url,
    ProxyHeaders proxyHeaders,
    ClientCertificate? clientCertificate,
    String? token,
    Future<T> Function(PaperlessNgxClient client) run,
  ) async {
    final client = PaperlessNgxClient(
      url: url,
      token: token,
      proxyHeaders: proxyHeaders,
      httpAdapter: ref.read(instanceHttpAdapterFactoryProvider)(
        clientCertificate,
      ),
      onError: _instanceErrorLogger(ref.read(appLoggerProvider)),
    );
    try {
      return await run(client);
    } finally {
      client.close();
    }
  }

  Future<T> _withNgxHeadless<T>(
    InstanceUrl url,
    ProxyHeaders proxyHeaders,
    ClientCertificate? clientCertificate,
    Future<T> Function(PaperlessNgxHeadless headless) run,
  ) async {
    final headless = PaperlessNgxHeadless(
      url: url,
      proxyHeaders: proxyHeaders,
      httpAdapter: ref.read(instanceHttpAdapterFactoryProvider)(
        clientCertificate,
      ),
      onError: _instanceErrorLogger(ref.read(appLoggerProvider)),
    );
    try {
      return await run(headless);
    } finally {
      headless.close();
    }
  }

  /// The single sign-on providers the Paperless-ngx Instance at [url]
  /// offers apps (Paperless-ngx 3.0 and newer); empty when it offers none
  /// or cannot be asked.
  Future<List<NgxSsoProvider>> fetchPaperlessNgxSsoProviders(
    InstanceUrl url, {
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) => _withNgxHeadless(
    url,
    proxyHeaders,
    clientCertificate,
    (h) => h.fetchProviders(),
  );

  /// Signs in to the Paperless-ngx Instance at [url] with single sign-on
  /// at [provider] (ADR 0006): the user signs in at the provider in the
  /// system browser, the Instance takes the provider's `id_token` and
  /// hands out the user's API Token, which is kept as an Account like a
  /// pasted one. Nothing of the sign-in but that token is kept.
  ///
  /// Returns [NgxSsoTwoFactorRequired] when the Paperless-ngx user has
  /// two-factor sign-in; finish with [verifyPaperlessNgxSsoTwoFactor].
  /// Throws [SsoCancelledError] when the user closed the browser,
  /// [SsoProviderError] when the provider refused, [SsoNotAcceptedError]
  /// when the Instance did, or another [InstanceError].
  Future<NgxSsoOutcome> signInToPaperlessNgxWithSso({
    required InstanceUrl url,
    required NgxSsoProvider provider,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final outcome = await _withNgxHeadless(
      url,
      proxyHeaders,
      clientCertificate,
      (headless) async {
        final scope =
            await headless.fetchScope(provider.id) ?? 'openid profile email';
        // The identity provider is no part of the Instance: it gets no
        // Client Certificate.
        final idp = IdentityProviderClient(
          httpAdapter: ref.read(instanceHttpAdapterFactoryProvider)(null),
        );
        final String idToken;
        try {
          final endpoints = await idp.fetchDiscovery(
            provider.openIdConfigurationUrl,
          );
          final pkce = SsoPkce.create();
          final callback = await ref
              .read(ssoBrowserProvider)
              .signIn(
                ssoAuthorizationUrl(
                  authorizationEndpoint: endpoints.authorization,
                  provider: provider,
                  scope: scope,
                  pkce: pkce,
                ),
              );
          idToken = await idp.exchangeCode(
            tokenEndpoint: endpoints.token,
            clientId: provider.clientId,
            code: ssoCodeFromCallback(callback, pkce),
            verifier: pkce.verifier,
          );
        } finally {
          idp.close();
        }
        return headless.signInWithIdToken(
          providerId: provider.id,
          clientId: provider.clientId,
          idToken: idToken,
        );
      },
    );
    if (outcome case NgxSsoSignedIn(:final token)) {
      await _connectNgxToken(url, token, proxyHeaders, clientCertificate);
    }
    return outcome;
  }

  /// Finishes a sign-in with single sign-on that asked for a two-factor
  /// [code], with the transient [sessionToken] of
  /// [NgxSsoTwoFactorRequired], and keeps the API Token as an Account.
  /// Throws [InvalidTwoFactorCodeError], [TwoFactorTicketExpiredError] or
  /// another [InstanceError].
  Future<void> verifyPaperlessNgxSsoTwoFactor({
    required InstanceUrl url,
    required String sessionToken,
    required String code,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final token = await _withNgxHeadless(
      url,
      proxyHeaders,
      clientCertificate,
      (h) => h.confirmTwoFactor(sessionToken: sessionToken, code: code),
    );
    await _connectNgxToken(url, token, proxyHeaders, clientCertificate);
  }

  Future<void> _connectNgxToken(
    InstanceUrl url,
    String token,
    ProxyHeaders proxyHeaders,
    ClientCertificate? clientCertificate,
  ) => connect(
    Credentials(
      url: url,
      apiKey: token,
      instanceType: InstanceType.paperlessNgx,
      proxyHeaders: proxyHeaders,
      clientCertificate: clientCertificate,
    ),
  );

  /// Checks that [url], with [proxyHeaders] and [clientCertificate] for a
  /// reverse proxy in front of it, reaches a supported Instance without authenticating, and tells
  /// which Instance Type it is: a set-up
  /// Paperless-AI Instance answers `/api/session`; when nothing there
  /// does, a Paperless-ngx Instance is recognised by its token endpoint.
  ///
  /// Throws an [InstanceError] otherwise: [UnsupportedVersionError] or
  /// [UnsupportedPaperlessNgxVersionError] for a too old Instance, and the
  /// error of the Paperless-AI check (usually [NotPaperlessAiError]) for
  /// anything else, such as a proxy login page. Does not change connection
  /// state or store credentials.
  Future<InstanceType> checkInstance(
    InstanceUrl url, {
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    try {
      await _withClient(
        url,
        proxyHeaders,
        clientCertificate,
        (client) => InstanceAuth(client).fetchReachableSession(),
      );
      return InstanceType.paperlessAi;
    } on NotPaperlessAiError {
      final ngx = await _withNgxClient(
        url,
        proxyHeaders,
        clientCertificate,
        null,
        (client) => PaperlessNgxAuth(client).isPaperlessNgx(),
      );
      if (ngx) return InstanceType.paperlessNgx;
      rethrow;
    }
  }

  /// Signs in to the Paperless-ngx Instance at [url] with [username],
  /// [password] and, for a user with two-factor sign-in, [code]. Keeps the
  /// API Token the Instance hands out as an Account, with [proxyHeaders]
  /// and [clientCertificate],
  /// and makes it the active one; never persists [password] or [code].
  ///
  /// Returns false, without connecting, when the Instance asks for a
  /// two-factor code that was not given. Throws [InvalidCredentialsError],
  /// [InvalidTwoFactorCodeError] or another [InstanceError].
  Future<bool> signInToPaperlessNgx({
    required InstanceUrl url,
    required String username,
    required String password,
    String? code,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final token = await _withNgxClient(
      url,
      proxyHeaders,
      clientCertificate,
      null,
      (client) =>
          PaperlessNgxAuth(client)
              .obtainToken(username: username, password: password, code: code),
    );
    if (token == null) return false;
    await connect(
      Credentials(
        url: url,
        apiKey: token,
        instanceType: InstanceType.paperlessNgx,
        proxyHeaders: proxyHeaders,
        clientCertificate: clientCertificate,
      ),
    );
    return true;
  }

  /// Signs in to [url] with [username] and [password] using this device's
  /// resolved name, then verifies the issued API Key, keeps only [url],
  /// [proxyHeaders], [clientCertificate] and the issued API Key as an
  /// Account, and makes it the
  /// active one. Never persists [password].
  Future<SignInResult> signIn({
    required InstanceUrl url,
    required String username,
    required String password,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final deviceName = await ref.read(deviceNameProvider.future);
    final result = await _withClient(
      url,
      proxyHeaders,
      clientCertificate,
      (client) => InstanceAuth(
        client,
      ).signIn(username: username, password: password, deviceName: deviceName),
    );
    if (result case SignInSuccess(:final apiKey)) {
      await _connect(
        Credentials(
          url: url,
          apiKey: apiKey,
          proxyHeaders: proxyHeaders,
          clientCertificate: clientCertificate,
        ),
        revokeOnFailure: true,
      );
    }
    return result;
  }

  /// Whether the Paperless-AI Instance at [url] lets apps sign in with
  /// single sign-on (4.10+, `login.appSso`), and the label of its button:
  /// the admin's label, or null for the app's own. Returns `(false, null)`
  /// when it does not or cannot be asked.
  Future<(bool, String?)> fetchPaperlessAiAppSso(
    InstanceUrl url, {
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    try {
      final session = await _withClient(
        url,
        proxyHeaders,
        clientCertificate,
        (client) => InstanceAuth(client).fetchSession(),
      );
      return (session.appSso, session.appSso ? session.ssoLabel : null);
    } on InstanceError {
      return (false, null);
    }
  }

  /// Signs in to the Paperless-AI Instance at [url] with single sign-on
  /// (4.10+): the Instance's sign-in opens in the system browser, the user
  /// confirms this device there, and the one-time code that comes back is
  /// exchanged for a personal API Key, kept as an Account like one from
  /// the password sign-in. Nothing of the sign-in but the key is kept.
  ///
  /// Throws [SsoCancelledError] when the user closed the browser,
  /// [SsoProviderError] when the Instance or its provider refused or the
  /// code expired, or another [InstanceError].
  Future<void> signInToPaperlessAiWithSso({
    required InstanceUrl url,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final deviceName = await ref.read(deviceNameProvider.future);
    final result = await _withClient(url, proxyHeaders, clientCertificate, (
      client,
    ) async {
      final auth = InstanceAuth(client);
      final pkce = SsoPkce.create();
      final callback = await ref
          .read(ssoBrowserProvider)
          .signIn(auth.appSsoUrl(pkce: pkce, deviceName: deviceName));
      return auth.exchangeSsoCode(
        code: ssoCodeFromCallback(callback, pkce),
        codeVerifier: pkce.verifier,
        deviceName: deviceName,
      );
    });
    await _connect(
      Credentials(
        url: url,
        apiKey: result.apiKey,
        proxyHeaders: proxyHeaders,
        clientCertificate: clientCertificate,
      ),
      revokeOnFailure: true,
    );
  }

  /// Completes a two-factor sign-in challenge for [url] using the transient
  /// [ticket] and verification [code], then verifies the issued API Key,
  /// keeps only [url], [proxyHeaders], [clientCertificate] and the issued
  /// API Key as an Account,
  /// and makes it the active one. Never persists [ticket] or [code].
  Future<void> verifyTwoFactor({
    required InstanceUrl url,
    required String ticket,
    required String code,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    ClientCertificate? clientCertificate,
  }) async {
    final result = await _withClient(
      url,
      proxyHeaders,
      clientCertificate,
      (client) =>
          InstanceAuth(client).verifyTwoFactor(ticket: ticket, code: code),
    );
    await _connect(
      Credentials(
        url: url,
        apiKey: result.apiKey,
        proxyHeaders: proxyHeaders,
        clientCertificate: clientCertificate,
      ),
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
  /// keeps [credentials] as an Account and makes it the active one.
  ///
  /// The check on Paperless-AI: [InstanceAuth.fetchUsableSession] passes
  /// and the key may read Documents. On Paperless-ngx: the Instance names
  /// the user behind the API Token. Throws an [InstanceError] otherwise;
  /// nothing is stored then.
  Future<void> connect(Credentials credentials) =>
      _connect(credentials, revokeOnFailure: false);

  Future<void> _connect(
    Credentials credentials, {
    required bool revokeOnFailure,
  }) async {
    final previous = switch (state.value) {
      Connected(:final account) => account.id,
      _ => null,
    };
    if (credentials.instanceType == InstanceType.paperlessNgx) {
      return _connectPaperlessNgx(credentials, previous);
    }
    final (session, account, replaced) = await _withCredentialsClient(
      credentials,
      (client) async {
        try {
          final session = await InstanceAuth(client).fetchUsableSession();
          await ScopeProbe(client).checkReadAccess();
          final (account, replaced) = await _keep(credentials, session.user);
          return (session, account, replaced);
        } on Object {
          if (revokeOnFailure) {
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
      await _withCredentialsClient(replaced, _signOutBestEffort);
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

  /// [_connect] for a Paperless-ngx Instance. Nothing is revoked on the
  /// way: Paperless-ngx has no endpoint for it, and the API Token is the
  /// one the user's other clients use as well.
  Future<void> _connectPaperlessNgx(
    Credentials credentials,
    String? previous,
  ) async {
    final user = await _withNgxClient(
      credentials.url,
      credentials.proxyHeaders,
      credentials.clientCertificate,
      credentials.apiKey,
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
  /// credentials stay the same, so the Instance client is kept.
  Future<void> rememberUser(String accountId, SessionUser? user) async {
    final account = _accounts.byId(accountId);
    if (account == null) return;
    if (account.username == user?.username &&
        account.displayName == user?.displayName) {
      return;
    }
    final updated = account.withSession(
      account.credentials,
      username: user?.username,
      displayName: user?.displayName,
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
        await _withCredentialsClient(status.credentials, _signOutBestEffort);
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

void Function(String method, String path, InstanceError error)
_instanceErrorLogger(AppLogger logger) => (method, path, error) {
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
/// Instance Type; the clients below follow it.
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

/// The Paperless-AI client for the current connection; null when
/// disconnected or when the active Account is not a Paperless-AI Instance.
/// Rebuilt (and the old one closed) when the credentials change. Feature
/// code talks to a Paperless-AI Instance only through this.
final instanceClientProvider = Provider<InstanceClient?>((ref) {
  final credentials = ref.watch(connectedCredentialsProvider);
  if (credentials == null ||
      credentials.instanceType != InstanceType.paperlessAi) {
    return null;
  }
  final logger = ref.watch(appLoggerProvider);
  final client = InstanceClient.forCredentials(
    credentials,
    httpAdapter: ref.watch(instanceHttpAdapterFactoryProvider)(
      credentials.clientCertificate,
    ),
    onError: _instanceErrorLogger(logger),
    now: ref.watch(nowProvider),
  );
  ref.onDispose(client.close);
  return client;
});

/// The Paperless-ngx client for the current connection; null when
/// disconnected or when the active Account is not a Paperless-ngx Instance.
/// Rebuilt (and the old one closed) when the credentials change. Feature
/// code talks to a Paperless-ngx Instance only through this.
final paperlessNgxClientProvider = Provider<PaperlessNgxClient?>((ref) {
  final credentials = ref.watch(connectedCredentialsProvider);
  if (credentials == null ||
      credentials.instanceType != InstanceType.paperlessNgx) {
    return null;
  }
  final client = PaperlessNgxClient.forCredentials(
    credentials,
    httpAdapter: ref.watch(instanceHttpAdapterFactoryProvider)(
      credentials.clientCertificate,
    ),
    onError: _instanceErrorLogger(ref.watch(appLoggerProvider)),
    now: ref.watch(nowProvider),
  );
  ref.onDispose(client.close);
  return client;
});
