import '../credentials/credentials.dart';
import 'instance_auth.dart';
import 'instance_client.dart';
import 'instance_client_factory.dart';
import 'instance_error.dart';
import 'paperless_ngx_auth.dart';
import 'paperless_ngx_client.dart';
import 'paperless_ngx_sso.dart';
import 'sso_browser.dart';

/// How a sign-in went, the same for every Instance Type.
sealed class SignInOutcome {
  const SignInOutcome();
}

/// The Instance handed out [credentials]. They are neither checked nor
/// stored yet: `ConnectionController.connect` does both, and revokes an
/// API Key that fails the check.
final class SignedIn extends SignInOutcome {
  const SignedIn(this.credentials);

  final Credentials credentials;

  @override
  String toString() => 'SignedIn($credentials)';
}

/// The Instance asks for a two-factor code: finish with
/// [InstanceSignIn.verifyTwoFactor].
final class TwoFactorRequired extends SignInOutcome {
  const TwoFactorRequired(this.challenge);

  final TwoFactorChallenge challenge;

  @override
  String toString() => 'TwoFactorRequired($challenge)';
}

/// What a sign-in needs to finish once the two-factor code is entered.
/// Transient: whoever holds it while the user types the code never
/// persists it and drops it on every way out.
sealed class TwoFactorChallenge {
  const TwoFactorChallenge();
}

/// Paperless-AI hands out a ticket that stands for the checked password.
final class TicketChallenge extends TwoFactorChallenge {
  const TicketChallenge(this.ticket);

  final String ticket;

  @override
  String toString() => 'TicketChallenge(<redacted>)';
}

/// Paperless-ngx hands out nothing: username and password go again with
/// the code, so they are held here until then.
final class CredentialsChallenge extends TwoFactorChallenge {
  const CredentialsChallenge({required this.username, required this.password});

  final String username;
  final String password;

  @override
  String toString() => 'CredentialsChallenge(<redacted>)';
}

/// Paperless-ngx signed the user in with single sign-on and waits for the
/// code under this session of its headless API.
final class SsoSessionChallenge extends TwoFactorChallenge {
  const SsoSessionChallenge(this.sessionToken);

  final String sessionToken;

  @override
  String toString() => 'SsoSessionChallenge(<redacted>)';
}

/// A way to sign in with single sign-on that an Instance offers apps.
sealed class SsoOffer {
  const SsoOffer();
}

/// A Paperless-AI Instance (4.10+) lets apps sign in through its own
/// single sign-on.
final class AppSsoOffer extends SsoOffer {
  const AppSsoOffer({this.label});

  /// The button label the admin chose; null for the app's own.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is AppSsoOffer && other.label == label;

  @override
  int get hashCode => label.hashCode;
}

/// A Paperless-ngx Instance (3.0+) names [provider] for apps to sign in at.
final class ProviderSsoOffer extends SsoOffer {
  const ProviderSsoOffer(this.provider);

  final NgxSsoProvider provider;
}

/// Signs in to one Instance: an adapter per Instance Type over its sign-in
/// protocols. It only talks to the Instance (and, for single sign-on on
/// Paperless-ngx, to the identity provider, ADR 0006). It keeps no state
/// and stores nothing: the password, the two-factor code and the values of
/// a single sign-on are gone when a call returns, except what a
/// [TwoFactorChallenge] hands back to the caller.
///
/// Every method throws an [InstanceError] when the sign-in fails.
abstract interface class InstanceSignIn {
  /// The adapter for the Instance of [type] reached with [settings].
  /// [deviceName] names the API Key a Paperless-AI Instance issues.
  factory InstanceSignIn({
    required InstanceType type,
    required ConnectionSettings settings,
    required InstanceClientFactory clients,
    required SsoBrowser browser,
    required Future<String> Function() deviceName,
  }) => switch (type) {
    InstanceType.paperlessAi => _PaperlessAiSignIn(
      settings,
      clients,
      browser,
      deviceName,
    ),
    InstanceType.paperlessNgx => _PaperlessNgxSignIn(
      settings,
      clients,
      browser,
    ),
  };

  /// The ways to sign in with single sign-on the Instance offers apps;
  /// empty when it offers none or cannot be asked.
  Future<List<SsoOffer>> fetchSsoOffers();

  /// Signs in with [username] and [password]. Throws
  /// [InvalidCredentialsError], [PasswordSignInDisabledError] or another
  /// [InstanceError].
  Future<SignInOutcome> withPassword({
    required String username,
    required String password,
  });

  /// Signs in with single sign-on as [offer] says, one of
  /// [fetchSsoOffers], in the system browser. Throws [SsoCancelledError]
  /// when the user closed the browser, [SsoProviderError] when the
  /// provider refused (on Paperless-AI also the Instance, or when the code
  /// expired), [SsoNotAcceptedError] when a Paperless-ngx Instance did, or
  /// another [InstanceError].
  Future<SignInOutcome> withSso(SsoOffer offer);

  /// Finishes the sign-in that asked for [challenge] with the two-factor
  /// [code]. Throws [InvalidTwoFactorCodeError],
  /// [TwoFactorTicketExpiredError], [TwoFactorLockedError] or another
  /// [InstanceError].
  Future<Credentials> verifyTwoFactor(
    TwoFactorChallenge challenge,
    String code,
  );
}

/// Paperless-AI: every way in ends in a personal API Key issued to the app.
class _PaperlessAiSignIn implements InstanceSignIn {
  const _PaperlessAiSignIn(
    this._settings,
    this._clients,
    this._browser,
    this._deviceName,
  );

  final ConnectionSettings _settings;
  final InstanceClientFactory _clients;
  final SsoBrowser _browser;
  final Future<String> Function() _deviceName;

  Future<T> _withAuth<T>(Future<T> Function(InstanceAuth auth) run) async {
    final InstanceClient client = _clients.paperlessAiAt(_settings);
    try {
      return await run(InstanceAuth(client));
    } finally {
      client.close();
    }
  }

  Credentials _issued(String apiKey) =>
      Credentials.at(_settings, apiKey: apiKey);

  @override
  Future<List<SsoOffer>> fetchSsoOffers() async {
    try {
      final session = await _withAuth((auth) => auth.fetchSession());
      return [if (session.appSso) AppSsoOffer(label: session.ssoLabel)];
    } on InstanceError {
      return const [];
    }
  }

  @override
  Future<SignInOutcome> withPassword({
    required String username,
    required String password,
  }) async {
    final deviceName = await _deviceName();
    final result = await _withAuth(
      (auth) => auth.signIn(
        username: username,
        password: password,
        deviceName: deviceName,
      ),
    );
    return switch (result) {
      SignInSuccess(:final apiKey) => SignedIn(_issued(apiKey)),
      SignInTwoFactorRequired(:final ticket) => TwoFactorRequired(
        TicketChallenge(ticket),
      ),
    };
  }

  /// The Instance's own sign-in opens in the browser, the user confirms
  /// this device there, and the one-time code that comes back is exchanged
  /// for the API Key.
  @override
  Future<SignInOutcome> withSso(SsoOffer offer) async {
    if (offer is! AppSsoOffer) throw ArgumentError.value(offer, 'offer');
    final deviceName = await _deviceName();
    final result = await _withAuth((auth) async {
      final pkce = SsoPkce.create();
      final callback = await _browser.signIn(
        auth.appSsoUrl(pkce: pkce, deviceName: deviceName),
      );
      return auth.exchangeSsoCode(
        code: ssoCodeFromCallback(callback, pkce),
        codeVerifier: pkce.verifier,
        deviceName: deviceName,
      );
    });
    return SignedIn(_issued(result.apiKey));
  }

  @override
  Future<Credentials> verifyTwoFactor(
    TwoFactorChallenge challenge,
    String code,
  ) async {
    if (challenge is! TicketChallenge) {
      throw ArgumentError.value(challenge, 'challenge');
    }
    final result = await _withAuth(
      (auth) => auth.verifyTwoFactor(ticket: challenge.ticket, code: code),
    );
    return _issued(result.apiKey);
  }
}

/// Paperless-ngx: every way in ends in the user's one API Token, which
/// their other clients use as well.
class _PaperlessNgxSignIn implements InstanceSignIn {
  const _PaperlessNgxSignIn(this._settings, this._clients, this._browser);

  final ConnectionSettings _settings;
  final InstanceClientFactory _clients;
  final SsoBrowser _browser;

  Future<T> _withHeadless<T>(
    Future<T> Function(PaperlessNgxHeadless headless) run,
  ) async {
    final headless = _clients.paperlessNgxHeadless(_settings);
    try {
      return await run(headless);
    } finally {
      headless.close();
    }
  }

  Credentials _credentials(String token) => Credentials.at(
    _settings,
    apiKey: token,
    instanceType: InstanceType.paperlessNgx,
  );

  @override
  Future<List<SsoOffer>> fetchSsoOffers() async => [
    for (final provider in await _withHeadless((h) => h.fetchProviders()))
      ProviderSsoOffer(provider),
  ];

  /// The API Token, or null when the Instance asks for a two-factor code
  /// that was not given.
  Future<String?> _obtainToken({
    required String username,
    required String password,
    String? code,
  }) async {
    final PaperlessNgxClient client = _clients.paperlessNgxAt(_settings);
    try {
      return await PaperlessNgxAuth(client)
          .obtainToken(username: username, password: password, code: code);
    } finally {
      client.close();
    }
  }

  @override
  Future<SignInOutcome> withPassword({
    required String username,
    required String password,
  }) async {
    final token = await _obtainToken(username: username, password: password);
    return token == null
        ? TwoFactorRequired(
            CredentialsChallenge(username: username, password: password),
          )
        : SignedIn(_credentials(token));
  }

  /// The user signs in at the provider in the browser (ADR 0006), and the
  /// Instance takes the provider's `id_token` for the API Token.
  @override
  Future<SignInOutcome> withSso(SsoOffer offer) async {
    if (offer is! ProviderSsoOffer) throw ArgumentError.value(offer, 'offer');
    final provider = offer.provider;
    final outcome = await _withHeadless((headless) async {
      final scope =
          await headless.fetchScope(provider.id) ?? 'openid profile email';
      final idToken = await _signInAtProvider(provider, scope);
      return headless.signInWithIdToken(
        providerId: provider.id,
        clientId: provider.clientId,
        idToken: idToken,
      );
    });
    return switch (outcome) {
      NgxSsoSignedIn(:final token) => SignedIn(_credentials(token)),
      NgxSsoTwoFactorRequired(:final sessionToken) => TwoFactorRequired(
        SsoSessionChallenge(sessionToken),
      ),
    };
  }

  /// The `id_token` of a sign-in at [provider]. The identity provider is
  /// no part of the Instance: it gets no Client Certificate and no Proxy
  /// Headers, and never plain HTTP.
  Future<String> _signInAtProvider(
    NgxSsoProvider provider,
    String scope,
  ) async {
    final idp = IdentityProviderClient(
      httpAdapter: _clients.httpAdapters(null, plainHttp: false),
    );
    try {
      final endpoints = await idp.fetchDiscovery(
        provider.openIdConfigurationUrl,
      );
      final pkce = SsoPkce.create();
      final callback = await _browser.signIn(
        ssoAuthorizationUrl(
          authorizationEndpoint: endpoints.authorization,
          provider: provider,
          scope: scope,
          pkce: pkce,
        ),
      );
      return await idp.exchangeCode(
        tokenEndpoint: endpoints.token,
        clientId: provider.clientId,
        code: ssoCodeFromCallback(callback, pkce),
        verifier: pkce.verifier,
      );
    } finally {
      idp.close();
    }
  }

  @override
  Future<Credentials> verifyTwoFactor(
    TwoFactorChallenge challenge,
    String code,
  ) async {
    final token = switch (challenge) {
      // Asked for a code again although one was sent: a wrong code.
      CredentialsChallenge(:final username, :final password) =>
        await _obtainToken(
              username: username,
              password: password,
              code: code,
            ) ??
            (throw const InvalidTwoFactorCodeError()),
      SsoSessionChallenge(:final sessionToken) => await _withHeadless(
        (h) => h.confirmTwoFactor(sessionToken: sessionToken, code: code),
      ),
      TicketChallenge() => throw ArgumentError.value(challenge, 'challenge'),
    };
    return _credentials(token);
  }
}
