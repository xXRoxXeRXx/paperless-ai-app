import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:paperless_ai/core/instance/instance_version.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart'
    show ssoRedirectUri;

// One part per domain (its models, state, helpers and routes), plus the
// shared base and the Document model.
part 'fake_instance/base.dart';
part 'fake_instance/calendar.dart';
part 'fake_instance/chat.dart';
part 'fake_instance/document_edits.dart';
part 'fake_instance/document_model.dart';
part 'fake_instance/documents.dart';
part 'fake_instance/downloads.dart';
part 'fake_instance/metadata.dart';
part 'fake_instance/notes.dart';
part 'fake_instance/pages.dart';
part 'fake_instance/saved_views.dart';
part 'fake_instance/session.dart';
part 'fake_instance/share_links.dart';
part 'fake_instance/trash.dart';
part 'fake_instance/upload.dart';

/// Archive mode of a [FakeInstance].
enum FakeArchiveMode { builtin, paperless }

/// How a fake Instance fails every upload before it keeps anything,
/// while its other requests are answered.
sealed class FakeUploadFailure {
  const FakeUploadFailure();

  /// The connection drops.
  const factory FakeUploadFailure.network() = _NetworkUploadFailure;

  /// The Instance answers with the HTTP 5xx [status].
  const factory FakeUploadFailure.status(int status) = _StatusUploadFailure;

  /// The answer to the upload [options] this failure gives: thrown or
  /// returned.
  ResponseBody answer(RequestOptions options) => switch (this) {
    _NetworkUploadFailure() => throw DioException.connectionError(
      requestOptions: options,
      reason: 'Connection failed',
      error: const SocketException('Network is unreachable'),
    ),
    _StatusUploadFailure(:final status) => ResponseBody.fromString(
      '<h1>Bad Gateway</h1>',
      status,
      headers: {
        Headers.contentTypeHeader: ['text/html'],
      },
    ),
  };
}

final class _NetworkUploadFailure extends FakeUploadFailure {
  const _NetworkUploadFailure();
}

final class _StatusUploadFailure extends FakeUploadFailure {
  const _StatusUploadFailure(this.status);

  final int status;
}

/// Network-level failures a [FakeInstance] can simulate. They are thrown
/// the same way dio's real IO adapter throws them.
enum FakeNetworkFailure { unreachable, certificate, timeout }

/// How the answer to a request gets lost after a fake Instance acted on it.
enum FakeLostAnswer {
  /// None comes in time.
  timeout,

  /// The connection closes before it.
  connection;

  Never lose(RequestOptions options) => throw switch (this) {
    timeout => DioException.receiveTimeout(
      timeout: options.receiveTimeout ?? Duration.zero,
      requestOptions: options,
    ),
    connection => DioException.connectionError(
      requestOptions: options,
      reason: 'Connection closed before full header was received',
      error: const HttpException(
        'Connection closed before full header was received',
      ),
    ),
  };
}

/// An in-memory Paperless-AI Instance behind dio's [HttpClientAdapter]
/// seam. It reproduces the v4.5 HTTP contract documented for spec #1
/// (auth order, error bodies, `/api/session`, scope checks, rate limit).
///
/// Use it by passing it as the adapter to the Instance client, or by
/// overriding `instanceHttpAdapterFactoryProvider` in widget tests.
///
/// Configure it through the public fields; inspect [requests] to check what
/// the app sent. The state and routes of each domain live in their own
/// part under `fake_instance/`; this file holds the request pipeline.
class FakeInstance extends _FakeInstanceBase
    with
        _Metadata,
        _Documents,
        _Downloads,
        _DocumentEdits,
        _Notes,
        _Pages,
        _SavedViews,
        _ShareLinks,
        _Trash,
        _Upload,
        _Chat,
        _Calendar,
        _Session
    implements HttpClientAdapter {
  FakeInstance({
    super.version = '4.8.0',
    super.archiveMode = FakeArchiveMode.builtin,
    super.ragEnabled = true,
    super.calendarEnabled = false,
    super.setupRequired = false,
    Map<String, FakeApiKey>? keys,
  }) : super(keys: keys ?? {validKey: const FakeApiKey()});

  /// Base URL to connect to.
  static const baseUrl = 'https://fake.instance';

  /// A personal key in the real `pai_<prefix>_<secret>` format, known by
  /// default with all scopes.
  static const validKey = 'pai_abcd1234_S3cretS3cretS3cretS3cret';

  /// Default username accepted by `POST /api/auth/token`.
  static const validUsername = 'alex';

  /// Default password accepted by `POST /api/auth/token`.
  static const validPassword = 'correct-horse-battery-staple';

  /// Default two-factor verification code accepted by `POST /api/auth/token`.
  static const validTwoFactorCode = '123456';

  /// The profile picture `GET /api/users/<id>/avatar` answers: a valid
  /// 1x1 PNG.
  static Uint8List get avatarBytes => base64Decode(_onePixelPng);

  /// The thumbnail `GET /api/documents/<id>/thumb` answers: a valid 1x1 PNG
  /// followed by the id, so every Document's bytes differ.
  static Uint8List thumbnailBytes(int id) => Uint8List.fromList([
    ...base64Decode(_onePixelPng),
    ...utf8.encode('$id'),
  ]);

  /// The file `GET /api/documents/<id>/file` answers: a tiny PDF for PDFs,
  /// otherwise the thumbnail PNG.
  static Uint8List fileBytes(FakeDocument document) =>
      document.mimeType == 'application/pdf'
      ? Uint8List.fromList(
          utf8.encode('%PDF-1.4\n% Document ${document.id}\n%%EOF\n'),
        )
      : thumbnailBytes(document.id);

  static const _onePixelPng =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYA'
      'AjCB0C8AAAAASUVORK5CYII=';

  /// Simulates a network failure for every request.
  FakeNetworkFailure? networkFailure;

  /// When set, every request answers with this HTTP 5xx status.
  int? serverErrorStatus;

  /// When true the host is not Paperless-AI 4.x: HTML 404 for everything
  /// (like a v3 Express app or another web server).
  bool notPaperlessAi = false;

  /// When true unauthenticated requests are redirected to `/login` (v3).
  bool redirectsToLogin = false;

  /// When set, an auth proxy sits in front of the Instance: a request
  /// without this header name and value is redirected to its sign-in page.
  (String, String)? proxyHeader;

  /// When false, `scope_missing` answers leave the scope out of the
  /// message (the scope is only ever named there).
  bool namesMissingScope = true;

  /// Lets a test fail single requests: return an HTTP status (for example
  /// 500) to answer [request] with, or null to answer it normally. Runs
  /// after auth and scope checks.
  int? Function(RequestOptions request)? failRequest;

  /// Lets a test lose the answer to [request], which the Instance handled:
  /// return how, or null to deliver it.
  FakeLostAnswer? Function(RequestOptions request)? loseAnswer;

  /// Lets a test hold single answers, like a page still on its way: return
  /// a future to deliver the answer to [request] (made from the Instance's
  /// state when asked) only once it completes, or null to deliver it at
  /// once. Runs after [failRequest].
  Future<void>? Function(RequestOptions request)? holdRequest;

  /// Every request the app sent, in order.
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    // Receives a multipart body, so the app's send progress advances.
    if (options.data is FormData) await requestStream?.drain<void>();
    switch (networkFailure) {
      case FakeNetworkFailure.unreachable:
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Failed host lookup',
          error: const SocketException('Failed host lookup: fake.instance'),
        );
      case FakeNetworkFailure.certificate:
        // The real IO adapter lets TLS errors through unwrapped.
        throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
      case FakeNetworkFailure.timeout:
        throw DioException.connectionTimeout(
          requestOptions: options,
          timeout: options.connectTimeout ?? Duration.zero,
        );
      case null:
        break;
    }
    if (serverErrorStatus != null) {
      return _html(serverErrorStatus!, '<h1>Bad Gateway</h1>');
    }
    if (proxyHeader case (final name, final value)
        when options.headers[name] != value) {
      return ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['https://auth.fake.instance/?rd=${options.uri}'],
        },
      );
    }
    if (redirectsToLogin) {
      return ResponseBody.fromString(
        'Found. Redirecting to /login',
        302,
        headers: {
          'location': ['/login'],
          'content-type': ['text/plain; charset=utf-8'],
        },
      );
    }
    if (notPaperlessAi) {
      return _html(
        404,
        '<pre>Cannot ${options.method} ${options.uri.path}</pre>',
      );
    }

    final path = _apiPath(options.uri.path);
    final method = options.method.toUpperCase();
    final key = _presentedKey(options);
    final account = key == null ? null : keys[key];

    // Public routes: answered before auth and rate limiting.
    if (method == 'GET' && path == '/api/session') {
      return _json(200, _session(account));
    }
    if (method == 'GET' && path == '/health') {
      return _json(200, {'status': 'healthy', 'version': version});
    }
    if (method == 'POST' && path == '/api/auth/token') {
      return _handleAuthToken(options);
    }

    // Auth, then rate limit, then scope (the server's hook order).
    if (account == null) {
      return _json(401, {'error': 'Authentication required'});
    }
    if (account.rateLimited) {
      final s = account.retryAfterSeconds;
      return _json(
        429,
        {
          'error':
              'Too many requests for this API key (5 per minute) '
              '– try again in $s s',
          'code': 'rate_limited',
        },
        headers: {
          'retry-after': ['$s'],
        },
      );
    }

    final (route, match) = _routeFor(method, path);
    if (route == null || match == null) {
      return _json(404, {'error': 'Route $method $path not found'});
    }
    if (route.adminOnly && account.role != 'admin') {
      return _json(403, {
        'error': 'Only administrators can do this',
        'code': 'admin_required',
      });
    }
    if (route.scope != null && !account.scopes.contains(route.scope)) {
      return _json(403, {
        'error': namesMissingScope
            ? 'The API key does not have the "${route.scope}" scope'
            : 'The API key lacks a required scope',
        'code': 'scope_missing',
      });
    }
    final failure = failRequest?.call(options);
    if (failure != null) {
      return _json(failure, {'error': 'Simulated failure'});
    }
    final answer = await route.handle(this, options, match);
    loseAnswer?.call(options)?.lose(options);
    await holdRequest?.call(options);
    return answer;
  }

  /// Every authenticated route, by domain. Patterns are anchored and no
  /// two of one method overlap, so the order does not matter.
  static final List<_Route> _routes = [
    ..._sessionRoutes,
    ..._libraryRoutes,
    ..._metadataRoutes,
    ..._documentRoutes,
    ..._downloadRoutes,
    ..._documentEditRoutes,
    ..._noteRoutes,
    ..._pageRoutes,
    ..._savedViewRoutes,
    ..._shareLinkRoutes,
    ..._trashRoutes,
    ..._uploadRoutes,
    ..._chatRoutes,
    ..._calendarRoutes,
  ];

  static (_Route?, RegExpMatch?) _routeFor(String method, String path) {
    for (final route in _routes) {
      if (route.method != method) continue;
      final match = route.pattern.firstMatch(path);
      if (match != null) return (route, match);
    }
    return (null, null);
  }

  @override
  void close({bool force = false}) {}

  String _apiPath(String path) {
    final base = Uri.parse(baseUrl).path;
    return path.startsWith(base) ? path.substring(base.length) : path;
  }
}

/// One route: method and path pattern; path parameters are regex groups
/// handed to the handler.
class _Route {
  _Route(
    this.method,
    String path,
    this.scope,
    this.handle, {
    this.adminOnly = false,
  }) : pattern = RegExp('^$path\$');

  final String method;
  final RegExp pattern;
  final String? scope;

  /// Members get 403 `admin_required` (checked before the scope).
  final bool adminOnly;
  final FutureOr<ResponseBody> Function(
    FakeInstance fake,
    RequestOptions options,
    RegExpMatch match,
  )
  handle;
}

/// The API Key a request presents, by header, or null.
String? _presentedKey(RequestOptions options) {
  String? header(String name) {
    for (final entry in options.headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value?.toString();
    }
    return null;
  }

  final apiKey = header('x-api-key');
  if (apiKey != null) return apiKey;
  final auth = header('authorization');
  final match = RegExp(r'^(Bearer|Token) (.+)$').firstMatch(auth ?? '');
  return match?.group(2);
}

ResponseBody _json(
  int status,
  Object body, {
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    ...headers,
  },
);

ResponseBody _html(int status, String body) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: ['text/html; charset=utf-8'],
  },
);
