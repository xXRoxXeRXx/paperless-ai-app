import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../credentials/credentials.dart';
import '../upload/upload_file.dart';
import 'cursor_page.dart';
import 'instance_error.dart';
import 'instance_url.dart';
import 'instance_version.dart';
import 'library.dart';
import 'session_info.dart';

/// What an API Key may do, found by side-effect-free scope probes.
class KeyScopes {
  const KeyScopes({
    required this.read,
    required this.chat,
    required this.upload,
    this.delete = false,
  });

  /// May read Documents (`read` scope).
  final bool read;

  /// May use the AI chat (`chat` scope).
  final bool chat;

  /// May add Documents (`upload` scope).
  final bool upload;

  /// May delete Documents (`delete` scope).
  final bool delete;
}

/// A file the Instance sent (a thumbnail or a Document file).
class InstanceBinary {
  const InstanceBinary({required this.bytes, this.contentType});

  final Uint8List bytes;

  /// The `Content-Type` the Instance sent, for example `image/png` or
  /// `application/pdf`. Null when it sent none.
  final String? contentType;
}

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

/// The HTTP seam under every [InstanceClient]. Null means dio's real
/// network adapter; tests override it with a fake Instance.
final instanceHttpAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// The only code in the app that talks to an Instance over the network.
///
/// * HTTPS only: it takes an [InstanceUrl], which cannot hold `http://`,
///   and never follows redirects (no silent downgrade, no login pages).
/// * The API Key goes in the `x-api-key` header of every request and
///   nowhere else. No logging interceptor is installed, so neither headers
///   nor bodies are printed.
/// * Every failure is thrown as an [InstanceError].
///
/// [httpAdapter] is the HTTP seam: tests pass a fake Instance there.
class InstanceClient {
  InstanceClient({
    required this.url,
    String? apiKey,
    HttpClientAdapter? httpAdapter,
    Duration timeout = const Duration(seconds: 15),
    this._onError,
  }) : _dio = Dio(
         BaseOptions(
           connectTimeout: timeout,
           receiveTimeout: timeout,
           sendTimeout: timeout,
           followRedirects: false,
           maxRedirects: 0,
           responseType: ResponseType.plain,
           validateStatus: (_) => true,
           headers: {'x-api-key': ?apiKey, 'accept': 'application/json'},
         ),
       ) {
    if (httpAdapter != null) _dio.httpClientAdapter = httpAdapter;
  }

  /// A client for the Instance and API Key in [credentials].
  InstanceClient.forCredentials(
    Credentials credentials, {
    HttpClientAdapter? httpAdapter,
    void Function(String method, String path, InstanceError error)? onError,
  }) : this(
         url: credentials.url,
         apiKey: credentials.apiKey,
         httpAdapter: httpAdapter,
         onError: onError,
       );

  final InstanceUrl url;
  final Dio _dio;
  final void Function(String method, String path, InstanceError error)?
  _onError;
  final _permissionErrors = StreamController<InstanceError>.broadcast();

  /// Every [MissingScopeError] and [ForbiddenError] a request ran into,
  /// except those of quiet requests (Capability detection itself). The
  /// Capabilities listen here to re-check what the API Key may do.
  Stream<InstanceError> get permissionErrors => _permissionErrors.stream;

  /// `GET /api/session`: version, archive mode, chat switch and whether the
  /// key is accepted. Public on the Instance and free of rate limiting.
  ///
  /// Throws [NotPaperlessAiError] when the answer is not a Paperless-AI 4.x
  /// session (HTML, redirect, missing version).
  Future<SessionInfo> fetchSession() async {
    final Object? json;
    try {
      json = await getJson('/api/session');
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
      json = await postJson('/api/auth/token', {
        'username': username,
        'password': password,
        'deviceName': deviceName,
      }, quiet: true);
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
      final token = json['token'];
      if (token is String && token.isNotEmpty) {
        return SignInSuccess(apiKey: token);
      }
    }
    throw const NotPaperlessAiError();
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
      json = await postJson('/api/auth/token', {
        'ticket': ticket,
        'code': code,
      }, quiet: true);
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
    if (json is Map) {
      final token = json['token'];
      if (token is String && token.isNotEmpty) {
        return SignInSuccess(apiKey: token);
      }
    }
    throw const NotPaperlessAiError();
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

  /// `GET /api/libraries`: the Libraries the key may read (Built-in
  /// Archive only; Companion Mode answers [ConflictError]). Part of
  /// Capability detection, so permission errors are not announced on
  /// [permissionErrors].
  Future<List<Library>> fetchLibraries() async {
    final json = await getJson('/api/libraries', quiet: true);
    return [
      if (json is List)
        for (final item in json) ?Library.tryParse(item),
    ];
  }

  /// `DELETE /api/auth/token`: revokes the active API Key on the Instance.
  /// Accepts any 2xx response (including 204 No Content).
  Future<void> signOut() => delete('/api/auth/token', quiet: true);

  /// `DELETE` a resource. Accepts any 2xx response (including 204 No Content).
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<void> delete(String path, {bool quiet = false}) => _guard(
    () async {
      final response = await _call<String>('DELETE', path);
      _expectSuccess(response, response.data);
    },
    method: 'DELETE',
    path: path,
    quiet: quiet,
  );

  /// Probes the `read`, `chat`, `upload` and `delete` scopes, one after the
  /// other so a failure (429, network) keeps its [InstanceError] type.
  Future<KeyScopes> probeScopes() async => KeyScopes(
    read: await probeRead(),
    chat: await _probeChat(),
    upload: await _probeUpload(),
    delete: await _probeDelete(),
  );

  /// Checks the key may read Documents (`read` scope), without changing
  /// anything. Throws the Instance's [MissingScopeError] when it may not.
  Future<void> checkReadAccess() => _readOneDocument();

  /// Whether the key may read Documents (`read` scope).
  Future<bool> probeRead() => _probe(() => _readOneDocument(quiet: true));

  Future<Object?> _readOneDocument({bool quiet = false}) => getJson(
    '/api/documents',
    query: {'limit': '1', 'count': 'false'},
    quiet: quiet,
  );

  /// Whether the key may use the AI chat (`chat` scope). Sends an empty
  /// search that the Instance rejects before running it.
  Future<bool> _probeChat() =>
      _probe(() => postJson('/api/rag/search', const {}, quiet: true));

  /// Whether the key may add Documents (`upload` scope). Sends an empty
  /// JSON body that the Instance rejects before storing anything.
  Future<bool> _probeUpload() =>
      _probe(() => postJson('/api/documents/upload', const {}, quiet: true));

  /// Whether the key may delete Documents (`delete` scope). Targets id `-1`,
  /// which the Instance rejects as invalid or not found only after checking
  /// the scope.
  Future<bool> _probeDelete() async {
    try {
      await delete('/api/documents/-1', quiet: true);
      return true;
    } on BadRequestError {
      return true;
    } on NotFoundError {
      return true;
    } on MissingScopeError {
      return false;
    }
  }

  /// Runs a side-effect-free scope probe: the Instance checks the scope
  /// before it validates the request, so a 400 (or success) means the key
  /// has the scope and [MissingScopeError] means it lacks it.
  Future<bool> _probe(Future<Object?> Function() request) async {
    try {
      await request();
      return true;
    } on BadRequestError {
      return true;
    } on MissingScopeError {
      return false;
    }
  }

  /// `GET` a JSON resource. Returns the decoded body.
  ///
  /// A [quiet] request does not announce permission errors on
  /// [permissionErrors].
  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool quiet = false,
  }) => _send('GET', path, query: query, quiet: quiet);

  /// `GET` one page of a cursor-paged list such as `/api/documents`.
  ///
  /// Always sends [limit] (without it the Instance falls back to its legacy
  /// page mode) and, after the first page, the [cursor] from the previous
  /// page's [CursorPage.nextCursor]. Keep [query] (filters, sort) the same
  /// for every page: the Instance rejects a cursor from another sort with
  /// [BadRequestError] `invalid_cursor`.
  ///
  /// [parseItem] turns one entry of `results` into a [T]; entries it
  /// returns null for are left out. Throws [NotPaperlessAiError] when the
  /// answer is not a list page.
  Future<CursorPage<T>> getPage<T>(
    String path, {
    required T? Function(Object? json) parseItem,
    String? cursor,
    int limit = 25,
    Map<String, String> query = const {},
  }) async {
    final json = await getJson(
      path,
      query: {...query, 'limit': '$limit', 'cursor': ?cursor},
    );
    if (json is! Map || json['results'] is! List) {
      throw const NotPaperlessAiError();
    }
    final next = json['nextCursor'];
    return CursorPage(
      items: [for (final item in json['results'] as List) ?parseItem(item)],
      nextCursor: next is String && next.isNotEmpty ? next : null,
    );
  }

  /// `GET` a binary resource such as `/api/documents/42/thumb` or
  /// `/api/documents/42/file`.
  ///
  /// Like every request, it authenticates with the `x-api-key` header
  /// only: the key never goes into the URL, so it cannot leak through an
  /// image URL, a cache key or a log. Errors are mapped the same way as for
  /// JSON requests; an HTML page instead of a file is
  /// [NotPaperlessAiError].
  Future<InstanceBinary> getBinary(String path, {Map<String, String>? query}) =>
      _guard(
        () async {
          final response = await _call<List<int>>(
            'GET',
            path,
            query: query,
            responseType: ResponseType.bytes,
            headers: {'accept': '*/*'},
          );
          final data = response.data ?? const <int>[];
          _expectSuccess(response, utf8.decode(data, allowMalformed: true));
          final contentType = response.headers.value(Headers.contentTypeHeader);
          if (contentType?.contains('text/html') ?? false) {
            throw const NotPaperlessAiError();
          }
          return InstanceBinary(
            bytes: data is Uint8List ? data : Uint8List.fromList(data),
            contentType: contentType?.split(';').first.trim(),
          );
        },
        method: 'GET',
        path: path,
      );

  /// `POST` a JSON body. Returns the decoded body. See [getJson] for
  /// [quiet].
  Future<Object?> postJson(String path, Object? body, {bool quiet = false}) =>
      _send('POST', path, body: body, quiet: quiet);

  /// `POST` a `multipart/form-data` body: [fields] (a field with several
  /// values is sent once per value) and each of [files] under its field
  /// name. Returns the decoded JSON answer.
  ///
  /// [headers] are added to the request, for example an
  /// `Idempotency-Key`. [onSendProgress] reports the bytes sent so far
  /// and the total.
  Future<Object?> postMultipart(
    String path, {
    Map<String, List<String>> fields = const {},
    required List<(String field, UploadFile file)> files,
    Map<String, String> headers = const {},
    void Function(int sent, int total)? onSendProgress,
  }) => _guard(
    () async {
      final form = FormData();
      for (final MapEntry(:key, :value) in fields.entries) {
        for (final v in value) {
          form.fields.add(MapEntry(key, v));
        }
      }
      for (final (field, file) in files) {
        form.files.add(
          MapEntry(
            field,
            MultipartFile.fromStream(
              file.openRead,
              file.length,
              filename: file.name,
              contentType: DioMediaType.parse(file.mimeType),
            ),
          ),
        );
      }
      final response = await _call<String>(
        'POST',
        path,
        body: form,
        headers: headers,
        onSendProgress: onSendProgress,
      );
      return _checkedJson(response);
    },
    method: 'POST',
    path: path,
  );

  /// How long a streamed answer may stay silent before it counts as
  /// timed out. The Instance sends a keep-alive comment every 15 seconds,
  /// so this is well above that.
  static const eventStreamIdleTimeout = Duration(seconds: 60);

  /// `POST` a JSON body and receive a server-sent event stream, such as a
  /// chat answer. Emits the response text as it arrives, in network-sized
  /// chunks (multi-byte characters are never split).
  ///
  /// An error answer before the stream starts (rate limit, missing scope,
  /// chat switched off) is emitted as its [InstanceError], like for
  /// [postJson]; so is a connection failure while streaming. Cancelling the
  /// subscription closes the connection, which stops the Instance from
  /// answering further.
  Stream<String> postEventStream(String path, Object? body) {
    final cancel = CancelToken();
    StreamSubscription<String>? subscription;
    late final StreamController<String> out;

    Future<void> start() async {
      try {
        final response = await _guard(
          () async {
            final response = await _call<ResponseBody>(
              'POST',
              path,
              body: body,
              responseType: ResponseType.stream,
              headers: {'accept': 'text/event-stream'},
              receiveTimeout: eventStreamIdleTimeout,
              cancelToken: cancel,
            );
            final status = response.statusCode ?? 0;
            if (status < 200 || status >= 300) {
              _expectSuccess(response, await _readText(response.data));
            }
            final contentType = response.headers.value(
              Headers.contentTypeHeader,
            );
            if (!(contentType?.contains('text/event-stream') ?? false)) {
              throw const NotPaperlessAiError();
            }
            return response;
          },
          method: 'POST',
          path: path,
        );
        if (cancel.isCancelled) {
          // Stopped while waiting for the answer: close it unread.
          await response.data?.stream.listen(null).cancel();
          await out.close();
          return;
        }
        subscription = utf8.decoder
            .bind(response.data!.stream)
            .listen(
              out.add,
              onError: (Object e, StackTrace s) {
                out.addError(
                  e is DioException
                      ? _mapException(e)
                      : const UnreachableError(),
                  s,
                );
                // cancelOnError ends the subscription without onDone.
                out.close();
              },
              onDone: out.close,
              cancelOnError: true,
            );
      } on Object catch (e, s) {
        if (!cancel.isCancelled) out.addError(e, s);
        await out.close();
      }
    }

    out = StreamController<String>(
      onListen: start,
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () async {
        cancel.cancel();
        await subscription?.cancel();
      },
    );
    return out.stream;
  }

  static Future<String?> _readText(ResponseBody? body) async {
    if (body == null) return null;
    return utf8.decoder.bind(body.stream).join();
  }

  /// Releases the connection pool.
  void close() {
    _dio.close(force: true);
    _permissionErrors.close();
  }

  Future<Object?> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool quiet = false,
  }) => _guard(
    () => _request(method, path, query: query, body: body),
    method: method,
    path: path,
    quiet: quiet,
  );

  /// Runs [request] and announces permission errors on [permissionErrors]
  /// unless the request is [quiet].
  Future<T> _guard<T>(
    Future<T> Function() request, {
    required String method,
    required String path,
    bool quiet = false,
  }) async {
    try {
      return await request();
    } on InstanceError catch (e) {
      if (!quiet) {
        _onError?.call(method, path, e);
      }
      final isPermissionError = e is MissingScopeError || e is ForbiddenError;
      if (isPermissionError && !quiet && !_permissionErrors.isClosed) {
        _permissionErrors.add(e);
      }
      rethrow;
    }
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final response = await _call<String>(
      method,
      path,
      query: query,
      body: body,
    );
    return _checkedJson(response);
  }

  /// The decoded JSON of a 2xx [response]; throws the matching
  /// [InstanceError] otherwise, or [NotPaperlessAiError] for non-JSON.
  static Object? _checkedJson(Response<String> response) {
    _expectSuccess(response, response.data);
    final contentType = response.headers.value(Headers.contentTypeHeader);
    if (!(contentType?.contains('json') ?? false)) {
      throw const NotPaperlessAiError();
    }
    return _jsonBody(contentType, response.data);
  }

  /// Sends one request; a transport failure becomes an [InstanceError].
  Future<Response<T>> _call<T>(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    ResponseType? responseType,
    Map<String, Object?>? headers,
    Duration? receiveTimeout,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      return await _dio.requestUri<T>(
        url.resolve(path, query),
        data: body,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          // Dio sets the multipart boundary itself.
          contentType: body == null || body is FormData
              ? null
              : Headers.jsonContentType,
          responseType: responseType,
          headers: headers,
          receiveTimeout: receiveTimeout,
        ),
      );
    } on DioException catch (e) {
      throw _mapException(e);
    }
  }

  /// Throws the matching [InstanceError] unless [response] has a 2xx
  /// status. [text] is the body as text, read for the error details.
  static void _expectSuccess(Response<Object?> response, String? text) {
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return;
    _throwFor(
      status: status,
      json: _jsonBody(response.headers.value(Headers.contentTypeHeader), text),
      retryAfter: response.headers.value('retry-after'),
    );
  }

  static InstanceError _mapException(DioException e) {
    final cause = e.error;
    if (cause is HandshakeException || cause is TlsException) {
      return const CertificateError();
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const TimeoutError(),
      DioExceptionType.badCertificate => const CertificateError(),
      _ => const UnreachableError(),
    };
  }

  /// The decoded body when it is JSON, otherwise null.
  static Object? _jsonBody(String? contentType, String? data) {
    final isJson = contentType?.contains('json') ?? false;
    if (!isJson || data == null || data.isEmpty) return null;
    try {
      return jsonDecode(data);
    } on FormatException {
      return null;
    }
  }

  /// Throws the [InstanceError] for a non-2xx answer.
  static Never _throwFor({
    required int status,
    required Object? json,
    required String? retryAfter,
  }) {
    final code = json is Map ? json['code'] as String? : null;
    if (status >= 300 && status < 400) throw const NotPaperlessAiError();
    if (status >= 500) throw InternalError(statusCode: status);
    throw switch (status) {
      401 => UnauthorizedError(code: code),
      403 when code == 'scope_missing' => MissingScopeError(
        scope: _scopeFrom(json),
      ),
      403 => ForbiddenError(code: code),
      404 => NotFoundError(code: code),
      409 => ConflictError(code: code),
      429 => RateLimitedError(retryAfter: _retryAfter(retryAfter)),
      _ => BadRequestError(statusCode: status, code: code),
    };
  }

  /// The scope only appears in the message: `... the "read" scope`.
  static ApiKeyScope? _scopeFrom(Object? json) {
    final message = json is Map ? json['error'] : null;
    if (message is! String) return null;
    return ApiKeyScope.tryParse(
      RegExp(r'"([a-z]+)" scope').firstMatch(message)?.group(1),
    );
  }

  static Duration? _retryAfter(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    if (seconds != null) return Duration(seconds: seconds < 1 ? 1 : seconds);
    if (header == null) return null;
    try {
      final at = HttpDate.parse(header);
      final wait = at.difference(DateTime.now());
      return wait.isNegative ? const Duration(seconds: 1) : wait;
    } on FormatException {
      return null;
    } on HttpException {
      return null;
    }
  }
}
