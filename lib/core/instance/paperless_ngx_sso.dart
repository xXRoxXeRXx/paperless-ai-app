import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'instance_error.dart';
import 'instance_response_parser.dart' as parser;
import 'instance_transport.dart';
import 'instance_url.dart';
import 'paperless_ngx_errors.dart';
import 'proxy_headers.dart';

/// The URL scheme the system browser returns to after a sign-in with
/// single sign-on. No `_`: RFC 3986 allows only letters, digits, `+`, `-`
/// and `.` in a scheme, so it is not the Android package name. Admins
/// register [ssoRedirectUri]; it never changes once released.
const ssoCallbackScheme = 'io.github.xxroxxerxx.paperlessai';

/// The redirect URI of every sign-in with single sign-on (ADR 0006).
const ssoRedirectUri = '$ssoCallbackScheme:/oauth/callback';

/// A single sign-on provider a Paperless-ngx Instance offers apps: an
/// OpenID Connect app of its django-allauth setup.
class NgxSsoProvider {
  const NgxSsoProvider({
    required this.id,
    required this.name,
    required this.clientId,
    required this.openIdConfigurationUrl,
  });

  /// The allauth `provider_id`, such as `keycloak`.
  final String id;

  /// The name the admin gave it, shown on the sign-in button.
  final String name;

  /// The client the Instance knows; the app signs in at the provider as
  /// this client, so the `id_token` is meant for the Instance.
  final String clientId;

  /// The provider's OpenID discovery document.
  final Uri openIdConfigurationUrl;

  @override
  bool operator ==(Object other) =>
      other is NgxSsoProvider &&
      other.id == id &&
      other.name == name &&
      other.clientId == clientId &&
      other.openIdConfigurationUrl == openIdConfigurationUrl;

  @override
  int get hashCode => Object.hash(id, name, clientId, openIdConfigurationUrl);

  @override
  String toString() => 'NgxSsoProvider($id)';
}

/// How a sign-in at a Paperless-ngx Instance with an `id_token` ended.
sealed class NgxSsoOutcome {
  const NgxSsoOutcome();
}

/// The Instance handed out the user's API Token.
final class NgxSsoSignedIn extends NgxSsoOutcome {
  const NgxSsoSignedIn(this.token);

  final String token;

  @override
  String toString() => 'NgxSsoSignedIn(<redacted>)';
}

/// The Paperless-ngx user has two-factor sign-in: the code goes with
/// [sessionToken] to [PaperlessNgxHeadless.confirmTwoFactor]. Transient:
/// never persisted.
final class NgxSsoTwoFactorRequired extends NgxSsoOutcome {
  const NgxSsoTwoFactorRequired(this.sessionToken);

  final String sessionToken;

  @override
  String toString() => 'NgxSsoTwoFactorRequired(<redacted>)';
}

/// The secrets of one sign-in with single sign-on: the PKCE verifier, its
/// S256 [challenge], and the [state] the callback must carry back. They
/// live in memory for that one sign-in.
class SsoPkce {
  const SsoPkce({
    required this.verifier,
    required this.challenge,
    required this.state,
  });

  /// Fresh random values from [random] (a secure one by default).
  factory SsoPkce.create([Random? random]) {
    final source = random ?? Random.secure();
    String token(int bytes) =>
        _base64Url([for (var i = 0; i < bytes; i++) source.nextInt(256)]);
    final verifier = token(32);
    return SsoPkce(
      verifier: verifier,
      challenge: challengeOf(verifier),
      state: token(16),
    );
  }

  /// The S256 challenge of [verifier] (RFC 7636).
  static String challengeOf(String verifier) =>
      _base64Url(sha256.convert(ascii.encode(verifier)).bytes);

  static String _base64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  final String verifier;
  final String challenge;
  final String state;

  @override
  String toString() => 'SsoPkce(<redacted>)';
}

/// The authorization request for [provider] at [authorizationEndpoint],
/// opened in the system browser.
Uri ssoAuthorizationUrl({
  required Uri authorizationEndpoint,
  required NgxSsoProvider provider,
  required String scope,
  required SsoPkce pkce,
}) => authorizationEndpoint.replace(
  queryParameters: {
    ...authorizationEndpoint.queryParameters,
    'client_id': provider.clientId,
    'redirect_uri': ssoRedirectUri,
    'response_type': 'code',
    'scope': scope,
    'state': pkce.state,
    'code_challenge': pkce.challenge,
    'code_challenge_method': 'S256',
  },
);

/// The authorization code in the browser's [callback] to
/// [ssoRedirectUri]. Throws [SsoProviderError] when the provider sent an
/// error, or when the callback is not for this sign-in (another [state],
/// or no code).
String ssoCodeFromCallback(Uri callback, SsoPkce pkce) {
  final params = callback.queryParameters;
  if (params['state'] != pkce.state) {
    throw const SsoProviderError(code: 'state_mismatch');
  }
  if (params['error'] case final error?) {
    throw SsoProviderError(
      code: error,
      description: params['error_description'],
    );
  }
  final code = params['code'];
  if (code == null || code.isEmpty) {
    throw const SsoProviderError(code: 'missing_code');
  }
  return code;
}

/// The django-allauth headless API of a Paperless-ngx Instance (3.0 and
/// newer), under `/api/auth/headless/`: which single sign-on providers it
/// offers apps, and the exchange of a provider's `id_token` for the
/// user's API Token (ADR 0006).
///
/// It keeps the transport rules of every Instance request: HTTPS (or local
/// HTTP the user allowed), no redirects followed, the Account's Proxy
/// Headers on every request. Cookies the Instance sets are kept only in
/// this object, for the one sign-in; [close] drops them.
class PaperlessNgxHeadless {
  PaperlessNgxHeadless({
    required InstanceUrl url,
    ProxyHeaders proxyHeaders = ProxyHeaders.none,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    void Function(String method, String path, InstanceError error)? onError,
  }) : _url = url,
       _transport = InstanceTransport(
         url: url,
         protocol: const _HeadlessProtocol(),
         proxyHeaders: proxyHeaders,
         httpAdapter: httpAdapter,
         timeout: timeout,
         onError: onError,
       );

  static const _app = '/api/auth/headless/app/v1';
  static const _browser = '/api/auth/headless/browser/v1';

  final InstanceUrl _url;
  final InstanceTransport _transport;
  final Map<String, String> _cookies = {};

  /// `GET …/app/v1/config`: the OpenID Connect providers the Instance
  /// lets apps sign in with. Empty when it offers none, or has no headless
  /// API (Paperless-ngx before 3.0) or cannot be asked.
  Future<List<NgxSsoProvider>> fetchProviders() async {
    final Object? json;
    try {
      json = _transport.checkedJson(await _call('GET', '$_app/config'));
    } on InstanceError {
      return const [];
    }
    final data = json is Map ? json['data'] : null;
    final social = data is Map ? data['socialaccount'] : null;
    final providers = social is Map ? social['providers'] : null;
    if (providers is! List) return const [];
    return [
      for (final p in providers)
        if (p is Map) ?_providerFrom(p),
    ];
  }

  static NgxSsoProvider? _providerFrom(Map<Object?, Object?> json) {
    final id = json['id'];
    final name = json['name'];
    final clientId = json['client_id'];
    final flows = json['flows'];
    final discovery = Uri.tryParse('${json['openid_configuration_url']}');
    if (id is! String || id.isEmpty || clientId is! String) return null;
    if (flows is List && !flows.contains('provider_token')) return null;
    // The app only asks a provider over HTTPS (see IdentityProviderClient),
    // so a provider it could not ask is not offered.
    if (json['openid_configuration_url'] is! String ||
        discovery == null ||
        discovery.scheme != 'https' ||
        !discovery.hasAuthority ||
        discovery.userInfo.isNotEmpty) {
      return null;
    }
    return NgxSsoProvider(
      id: id,
      name: name is String && name.trim().isNotEmpty ? name.trim() : id,
      clientId: clientId,
      openIdConfigurationUrl: discovery,
    );
  }

  /// The scope the Instance itself asks [providerId] for, so the app's
  /// sign-in gets the claims the admin set up (such as groups). Read from
  /// where the Instance would send a browser (`POST …/browser/v1/auth/
  /// provider/redirect`, not followed). Null when it cannot be read.
  Future<String?> fetchScope(String providerId) async {
    try {
      // Any browser endpoint sets the CSRF cookie the POST needs.
      await _call('GET', '$_browser/config');
      final csrf = _cookies['csrftoken'];
      if (csrf == null) return null;
      final response = await _call(
        'POST',
        '$_browser/auth/provider/redirect',
        body: {
          'provider': providerId,
          'process': 'login',
          'callback_url': _url.toString(),
          'csrfmiddlewaretoken': csrf,
        },
        form: true,
        headers: {
          'x-csrftoken': csrf,
          // Django refuses an HTTPS POST with neither Origin nor Referer.
          'referer': _url.toString(),
        },
      );
      final status = response.statusCode ?? 0;
      if (status < 300 || status >= 400) return null;
      final location = Uri.tryParse(response.headers.value('location') ?? '');
      final scope = location?.queryParameters['scope']?.trim();
      return scope == null || scope.isEmpty ? null : scope;
    } on InstanceError {
      return null;
    }
  }

  /// `POST …/app/v1/auth/provider/token`: hands the provider's [idToken]
  /// to the Instance, which answers with the user's API Token (an existing
  /// one is reused, not rotated) or asks for a two-factor code.
  ///
  /// Throws [SsoNotAcceptedError] when the Instance refuses the sign-in,
  /// or another [InstanceError].
  Future<NgxSsoOutcome> signInWithIdToken({
    required String providerId,
    required String clientId,
    required String idToken,
  }) async {
    const path = '$_app/auth/provider/token';
    return _transport.guard(
      () async {
        final response = await _call(
          'POST',
          path,
          body: {
            'provider': providerId,
            'process': 'login',
            'token': {'client_id': clientId, 'id_token': idToken},
          },
        );
        final status = response.statusCode ?? 0;
        final json = _jsonOf(response);
        if (parser.isSuccessStatus(status)) {
          return NgxSsoSignedIn(
            _accessToken(json) ?? (throw const NotPaperlessAiError()),
          );
        }
        if (status == 401) {
          final session = _meta(json)?['session_token'];
          if (_isPending(json, 'mfa_authenticate') &&
              session is String &&
              session.isNotEmpty) {
            return NgxSsoTwoFactorRequired(session);
          }
          throw const SsoNotAcceptedError();
        }
        if (status == 400 || status == 403 || status == 409) {
          throw const SsoNotAcceptedError();
        }
        _transport.expectSuccess(response, response.data);
        throw const NotPaperlessAiError();
      },
      method: 'POST',
      path: path,
    );
  }

  /// `POST …/app/v1/auth/2fa/authenticate`: finishes a sign-in that asked
  /// for a two-factor [code] (a TOTP or recovery code) and returns the
  /// user's API Token.
  ///
  /// Throws [InvalidTwoFactorCodeError] for a wrong code and
  /// [TwoFactorTicketExpiredError] when [sessionToken] is no longer valid.
  Future<String> confirmTwoFactor({
    required String sessionToken,
    required String code,
  }) async {
    const path = '$_app/auth/2fa/authenticate';
    return _transport.guard(
      () async {
        final response = await _call(
          'POST',
          path,
          body: {'code': code},
          headers: {'x-session-token': sessionToken},
        );
        final status = response.statusCode ?? 0;
        if (parser.isSuccessStatus(status)) {
          return _accessToken(_jsonOf(response)) ??
              (throw const NotPaperlessAiError());
        }
        if (status == 400) throw const InvalidTwoFactorCodeError();
        if (status == 401 || status == 409 || status == 410) {
          throw const TwoFactorTicketExpiredError();
        }
        _transport.expectSuccess(response, response.data);
        throw const NotPaperlessAiError();
      },
      method: 'POST',
      path: path,
    );
  }

  /// Releases the connection pool and forgets the cookies.
  void close() {
    _cookies.clear();
    _transport.close();
  }

  Future<Response<String>> _call(
    String method,
    String path, {
    Object? body,
    bool form = false,
    Map<String, String> headers = const {},
  }) async {
    final response = await _transport.call<String>(
      method,
      path,
      body: body,
      contentType: form ? Headers.formUrlEncodedContentType : null,
      headers: {
        if (_cookies.isNotEmpty)
          'cookie': [
            for (final MapEntry(:key, :value) in _cookies.entries)
              '$key=$value',
          ].join('; '),
        ...headers,
      },
    );
    for (final header in response.headers['set-cookie'] ?? const <String>[]) {
      final pair = header.split(';').first;
      final at = pair.indexOf('=');
      if (at > 0) {
        _cookies[pair.substring(0, at).trim()] = pair.substring(at + 1);
      }
    }
    return response;
  }

  static Object? _jsonOf(Response<String> response) => parser.parseJsonBody(
    response.headers.value(Headers.contentTypeHeader),
    response.data,
  );

  static Map<Object?, Object?>? _meta(Object? json) =>
      json is Map && json['meta'] is Map ? json['meta'] as Map : null;

  static String? _accessToken(Object? json) =>
      switch (_meta(json)?['access_token']) {
        final String token when token.isNotEmpty => token,
        _ => null,
      };

  static bool _isPending(Object? json, String flow) {
    final data = json is Map ? json['data'] : null;
    final flows = data is Map ? data['flows'] : null;
    return flows is List &&
        flows.any(
          (f) => f is Map && f['id'] == flow && f['is_pending'] == true,
        );
  }
}

/// The headless API on an [InstanceTransport]: JSON in English, paths as
/// given (allauth's have no trailing slash), Paperless-ngx's error
/// mapping.
class _HeadlessProtocol extends InstanceProtocol {
  const _HeadlessProtocol();

  @override
  Map<String, Object?> get headers => const {
    'accept': 'application/json',
    'accept-language': 'en',
  };

  @override
  InstanceError mapError({
    required int status,
    required Object? json,
    required String? retryAfter,
    required DateTime Function() now,
  }) => mapPaperlessNgxHttpError(
    status: status,
    json: json,
    retryAfter: retryAfter,
    now: now,
  );

  @override
  bool isPermissionError(InstanceError error) => false;
}

/// Where a provider's OpenID discovery document says to sign in and to
/// exchange the code.
class OidcEndpoints {
  const OidcEndpoints({required this.authorization, required this.token});

  final Uri authorization;
  final Uri token;
}

/// The identity provider of a Paperless-ngx Instance, asked only while
/// the user signs in (ADR 0006): its discovery document and its token
/// endpoint. HTTPS only, even when the user allowed local HTTP for the
/// Instance; redirects are never followed; no Proxy Headers, no API
/// Token, no logging of bodies.
class IdentityProviderClient {
  IdentityProviderClient({
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
  }) : _dio = Dio(
         BaseOptions(
           connectTimeout: timeout,
           receiveTimeout: timeout,
           sendTimeout: timeout,
           followRedirects: false,
           maxRedirects: 0,
           responseType: ResponseType.plain,
           validateStatus: (_) => true,
           headers: {'accept': 'application/json'},
         ),
       ) {
    if (httpAdapter != null) _dio.httpClientAdapter = httpAdapter;
  }

  final Dio _dio;

  /// The authorization and token endpoints from the discovery document at
  /// [url]. Throws [SsoProviderError] when it names none, [InsecureUrlError]
  /// for a URL that is not HTTPS, or another [InstanceError].
  Future<OidcEndpoints> fetchDiscovery(Uri url) async {
    final json = await _send(url, (uri) => _dio.getUri<String>(uri));
    final authorization = _httpsUri(
      json is Map ? json['authorization_endpoint'] : null,
    );
    final token = _httpsUri(json is Map ? json['token_endpoint'] : null);
    if (authorization == null || token == null) {
      throw const SsoProviderError(code: 'invalid_discovery');
    }
    return OidcEndpoints(authorization: authorization, token: token);
  }

  /// Exchanges the authorization [code] at [tokenEndpoint] for the
  /// `id_token`, proving the sign-in with the PKCE [verifier]. Throws
  /// [SsoProviderError] with the provider's OAuth error, or another
  /// [InstanceError].
  Future<String> exchangeCode({
    required Uri tokenEndpoint,
    required String clientId,
    required String code,
    required String verifier,
  }) async {
    final json = await _send(
      tokenEndpoint,
      (uri) => _dio.postUri<String>(
        uri,
        data: {
          'grant_type': 'authorization_code',
          'client_id': clientId,
          'code': code,
          'redirect_uri': ssoRedirectUri,
          'code_verifier': verifier,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      ),
    );
    final idToken = json is Map ? json['id_token'] : null;
    if (idToken is! String || idToken.isEmpty) {
      throw const SsoProviderError(code: 'missing_id_token');
    }
    return idToken;
  }

  /// Releases the connection pool.
  void close() => _dio.close(force: true);

  Future<Object?> _send(
    Uri uri,
    Future<Response<String>> Function(Uri uri) request,
  ) async {
    if (uri.scheme != 'https') throw const InsecureUrlError();
    final Response<String> response;
    try {
      response = await request(uri);
    } on DioException catch (e) {
      throw parser.mapDioException(e);
    }
    final status = response.statusCode ?? 0;
    final json = parser.parseJsonBody(
      response.headers.value(Headers.contentTypeHeader),
      response.data,
    );
    if (parser.isSuccessStatus(status)) return json;
    if (status >= 500) throw InternalError(statusCode: status);
    final error = json is Map ? json['error'] : null;
    final description = json is Map ? json['error_description'] : null;
    throw SsoProviderError(
      code: error is String ? error : 'http_$status',
      description: description is String ? description : null,
    );
  }

  static Uri? _httpsUri(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    return uri != null && uri.scheme == 'https' && uri.hasAuthority
        ? uri
        : null;
  }
}
