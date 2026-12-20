import 'dart:io';

import 'instance_client.dart';
import 'instance_error.dart';
import 'paperless_ngx_sso.dart' show SsoPkce, ssoRedirectUri;
import 'instance_version.dart';
import 'session_info.dart';

/// The outcome of signing in with `POST /api/auth/token`.
sealed class SignInResult {
  const SignInResult();
}

/// Sign-in succeeded and the Instance issued a personal API Key.
final class SignInSuccess extends SignInResult {
  const SignInSuccess({required this.apiKey});

  final String apiKey;

  @override
  String toString() => 'SignInSuccess(apiKey: <redacted>)';
}

/// Sign-in requires a two-factor verification code before the Instance issues
/// an API Key. Keep [ticket] only in transient UI state and never persist it.
final class SignInTwoFactorRequired extends SignInResult {
  const SignInTwoFactorRequired({required this.ticket});

  final String ticket;

  @override
  String toString() => 'SignInTwoFactorRequired(ticket: <redacted>)';
}

/// Session, sign-in and sign-out workflows on top of an [InstanceClient].
class InstanceAuth {
  const InstanceAuth(this._client);

  final InstanceClient _client;

  /// `GET /api/session`: version, archive mode, chat switch and whether the
  /// key is accepted. Public on the Instance and free of rate limiting.
  ///
  /// Throws [NotPaperlessAiError] when the answer is not a Paperless-AI 4.x
  /// session (HTML, redirect, missing version).
  Future<SessionInfo> fetchSession() async {
    final Object? json;
    try {
      json = await _client.getJson('/api/session');
    } on NotFoundError {
      throw const NotPaperlessAiError();
    } on BadRequestError {
      throw const NotPaperlessAiError();
    }
    final session = SessionInfo.tryParse(json);
    if (session == null) throw const NotPaperlessAiError();
    return session;
  }

  /// [fetchSession], then checks the app can work with this Instance:
  /// Paperless-AI [minimumInstanceVersion] or newer
  /// ([UnsupportedVersionError]) and set up ([InstanceNotSetUpError]).
  /// Does not require authentication.
  Future<SessionInfo> fetchReachableSession() async {
    final session = await fetchSession();
    if (!isSupportedVersion(session.version)) {
      throw UnsupportedVersionError(
        found: session.version,
        minimum: minimumInstanceVersion,
      );
    }
    if (session.setupRequired || session.archive == null) {
      throw const InstanceNotSetUpError();
    }
    return session;
  }

  /// [fetchReachableSession], then checks the API Key is accepted
  /// ([UnauthorizedError]).
  Future<SessionInfo> fetchUsableSession() async {
    final session = await fetchReachableSession();
    if (!session.authenticated) throw const UnauthorizedError();
    return session;
  }

  /// `POST /api/auth/token`: signs in with [username], [password] and
  /// [deviceName], omitting `scopes` so the Instance grants its default app
  /// scopes.
  ///
  /// Throws [InvalidCredentialsError] on HTTP 401,
  /// [PasswordSignInDisabledError] when password sign-in is disabled,
  /// [RateLimitedError] on HTTP 429, or [NotPaperlessAiError] if the answer
  /// does not carry an API Key.
  Future<SignInResult> signIn({
    required String username,
    required String password,
    required String deviceName,
  }) async {
    final Object? json;
    try {
      json = await _client.postJson('/api/auth/token', {
        'username': username,
        'password': password,
        'deviceName': deviceName,
      });
    } on UnauthorizedError {
      throw const InvalidCredentialsError();
    } on ForbiddenError catch (e) {
      if (e.code == 'password_login_disabled' ||
          e.code == 'password_auth_disabled' ||
          e.code == 'local_login_disabled') {
        throw const PasswordSignInDisabledError();
      }
      rethrow;
    }
    if (json is Map) {
      if (json['twoFactor'] == true) {
        final ticket = json['ticket'];
        if (ticket is String && ticket.isNotEmpty) {
          return SignInTwoFactorRequired(ticket: ticket);
        }
      }
    }
    return _successFrom(json) ?? (throw const NotPaperlessAiError());
  }

  /// `POST /api/auth/token`: completes a two-factor sign-in challenge by
  /// exchanging the transient [ticket] and verification [code] for an API Key.
  ///
  /// Throws [InvalidTwoFactorCodeError] on a wrong code,
  /// [TwoFactorTicketExpiredError] when the ticket expired or is invalid,
  /// [TwoFactorLockedError] on 2FA lockout, [RateLimitedError] on HTTP 429,
  /// or [NotPaperlessAiError] if the answer does not carry an API Key.
  Future<SignInSuccess> verifyTwoFactor({
    required String ticket,
    required String code,
  }) async {
    final Object? json;
    try {
      json = await _client.postJson('/api/auth/token', {
        'ticket': ticket,
        'code': code,
      });
    } on UnauthorizedError catch (e) {
      throw _mapTwoFactorErrorCode(e.code) ?? const InvalidTwoFactorCodeError();
    } on ForbiddenError catch (e) {
      final mapped = _mapTwoFactorErrorCode(e.code);
      if (mapped != null) throw mapped;
      rethrow;
    } on BadRequestError catch (e) {
      if (e.statusCode == 423) throw const TwoFactorLockedError();
      final mapped = _mapTwoFactorErrorCode(e.code);
      if (mapped != null) throw mapped;
      rethrow;
    }
    return _successFrom(json) ?? (throw const NotPaperlessAiError());
  }

  /// The page that starts a sign-in with single sign-on for this app
  /// (Paperless-AI 4.10+), opened in the system browser: the Instance
  /// signs the user in at its provider, asks them to confirm the app
  /// named [deviceName], and sends the browser back to [ssoRedirectUri]
  /// with a one-time code and [SsoPkce.state].
  ///
  /// Throws [SsoNeedsHttpsError] for a plain HTTP Instance reached by a
  /// name: the browser resolves it on its own, outside the app's local
  /// network check (ADR 0009). An IP address is opened as it is.
  Uri appSsoUrl({required SsoPkce pkce, required String deviceName}) {
    final url = _client.url;
    if (url.isPlainHttp && InternetAddress.tryParse(url.uri.host) == null) {
      throw const SsoNeedsHttpsError();
    }
    return url.resolve('/api/auth/oidc/login', {
      'app': '1',
      'redirect_uri': ssoRedirectUri,
      'code_challenge': pkce.challenge,
      'code_challenge_method': 'S256',
      'state': pkce.state,
      'device_name': deviceName,
    });
  }

  /// `POST /api/auth/token`: exchanges the one-time [code] of a sign-in
  /// with single sign-on, proven with the PKCE [codeVerifier], for a
  /// personal API Key named after [deviceName].
  ///
  /// Throws [SsoProviderError] with code `invalid_code` when the code
  /// expired, was used or does not match the verifier, or another
  /// [InstanceError].
  Future<SignInSuccess> exchangeSsoCode({
    required String code,
    required String codeVerifier,
    required String deviceName,
  }) async {
    final Object? json;
    try {
      json = await _client.postJson('/api/auth/token', {
        'code': code,
        'codeVerifier': codeVerifier,
        'deviceName': deviceName,
      });
    } on BadRequestError catch (e) {
      if (e.statusCode == 400) {
        throw SsoProviderError(code: e.code ?? 'invalid_code');
      }
      rethrow;
    }
    return _successFrom(json) ?? (throw const NotPaperlessAiError());
  }

  /// The issued API Key in an `/api/auth/token` answer, or null when the
  /// answer carries none.
  static SignInSuccess? _successFrom(Object? json) {
    final token = json is Map ? json['token'] : null;
    return token is String && token.isNotEmpty
        ? SignInSuccess(apiKey: token)
        : null;
  }

  static InstanceError? _mapTwoFactorErrorCode(String? code) {
    if (code == null) return null;
    final lower = code.toLowerCase();
    if (lower.contains('lock')) return const TwoFactorLockedError();
    if (lower.contains('ticket') || lower.contains('expired')) {
      return const TwoFactorTicketExpiredError();
    }
    if (lower.contains('2fa') ||
        lower.contains('totp') ||
        lower.contains('code')) {
      return const InvalidTwoFactorCodeError();
    }
    return null;
  }

  /// `DELETE /api/auth/token`: revokes the active API Key on the Instance.
  /// Accepts any 2xx response (including 204 No Content).
  Future<void> signOut() => _client.delete('/api/auth/token');
}
