import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Archive mode of a [FakeInstance].
enum FakeArchiveMode { builtin, paperless }

/// Network-level failures a [FakeInstance] can simulate. They are thrown
/// the same way dio's real IO adapter throws them.
enum FakeNetworkFailure { unreachable, certificate, timeout }

/// One API Key known to a [FakeInstance].
class FakeApiKey {
  const FakeApiKey({
    this.scopes = allScopes,
    this.username = 'anna',
    this.role = 'member',
    this.rateLimited = false,
    this.retryAfterSeconds = 12,
  }) : legacy = false;

  /// The pre-4.5 global key: admin with every scope, no `user` in session.
  const FakeApiKey.legacy()
    : scopes = allScopes,
      username = '',
      role = 'admin',
      rateLimited = false,
      retryAfterSeconds = 12,
      legacy = true;

  static const allScopes = {
    'read', 'write', 'delete', 'metadata', 'upload', 'chat', 'mcp', //
    'webhook', 'admin',
  };

  final Set<String> scopes;
  final String username;
  final String role;
  final bool legacy;

  /// When true every counted request returns 429 with `Retry-After`.
  final bool rateLimited;
  final int retryAfterSeconds;

  FakeApiKey copyWith({Set<String>? scopes, bool? rateLimited}) => FakeApiKey(
    scopes: scopes ?? this.scopes,
    username: username,
    role: role,
    rateLimited: rateLimited ?? this.rateLimited,
    retryAfterSeconds: retryAfterSeconds,
  );
}

/// One Library of a [FakeInstance] in the Built-in Archive. [role] is the
/// caller's role (`viewer`, `editor`, `owner`, or null for a non-member
/// administrator).
class FakeLibrary {
  const FakeLibrary({required this.id, required this.name, this.role});

  final int id;
  final String name;
  final String? role;
}

/// One Document of a [FakeInstance], listed by `GET /api/documents`.
class FakeDocument {
  const FakeDocument(this.id, {String? title})
    : title = title ?? 'Document $id';

  final int id;
  final String title;
}

/// An in-memory Paperless-AI Instance behind dio's [HttpClientAdapter]
/// seam. It reproduces the v4.5 HTTP contract documented for spec #1
/// (auth order, error bodies, `/api/session`, scope checks, rate limit).
///
/// Use it by passing it as the adapter to the Instance client, or by
/// overriding `instanceHttpAdapterProvider` in widget tests.
///
/// Configure it through the public fields; inspect [requests] to check what
/// the app sent.
class FakeInstance implements HttpClientAdapter {
  FakeInstance({
    this.version = '4.5.2',
    this.archiveMode = FakeArchiveMode.builtin,
    this.ragEnabled = true,
    this.setupRequired = false,
    Map<String, FakeApiKey>? keys,
  }) : keys = keys ?? {validKey: const FakeApiKey()};

  /// Base URL to connect to.
  static const baseUrl = 'https://fake.instance';

  /// A personal key in the real `pai_<prefix>_<secret>` format, known by
  /// default with all scopes.
  static const validKey = 'pai_abcd1234_S3cretS3cretS3cretS3cret';

  /// The Documents `GET /api/documents` lists, in this order, cursor-paged.
  List<FakeDocument> documents = const [
    FakeDocument(42, title: 'Invoice ACME 2026-10'),
  ];

  /// The Libraries `GET /api/libraries` lists (Built-in Archive only).
  List<FakeLibrary> libraries = const [
    FakeLibrary(id: 1, name: 'Household', role: 'editor'),
    FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
  ];

  String version;
  FakeArchiveMode archiveMode;
  bool ragEnabled;
  bool setupRequired;
  final Map<String, FakeApiKey> keys;

  /// Simulates a network failure for every request.
  FakeNetworkFailure? networkFailure;

  /// When set, every request answers with this HTTP 5xx status.
  int? serverErrorStatus;

  /// When true the host is not Paperless-AI 4.x: HTML 404 for everything
  /// (like a v3 Express app or another web server).
  bool notPaperlessAi = false;

  /// When true unauthenticated requests are redirected to `/login` (v3).
  bool redirectsToLogin = false;

  /// When false, `scope_missing` answers leave the scope out of the
  /// message (the scope is only ever named there).
  bool namesMissingScope = true;

  /// Every request the app sent, in order.
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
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

    final route = _routes['$method $path'];
    if (route == null) {
      return _json(404, {'error': 'Route $method $path not found'});
    }
    if (route.adminOnly && account.role != 'admin') {
      return _json(403, {
        'error': 'Only administrators can do this',
        'code': 'admin_required',
      });
    }
    if (!account.scopes.contains(route.scope)) {
      return _json(403, {
        'error': namesMissingScope
            ? 'The API key does not have the "${route.scope}" scope'
            : 'The API key lacks a required scope',
        'code': 'scope_missing',
      });
    }
    return route.handle(this, options);
  }

  @override
  void close({bool force = false}) {}

  String _apiPath(String path) {
    final base = Uri.parse(baseUrl).path;
    return path.startsWith(base) ? path.substring(base.length) : path;
  }

  static String? _presentedKey(RequestOptions options) {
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

  Map<String, Object?> _session(FakeApiKey? account) {
    final versionParts = version.split('.').map(int.tryParse).toList();
    final is45 =
        versionParts.length >= 2 &&
        ((versionParts[0] ?? 0) > 4 ||
            ((versionParts[0] ?? 0) == 4 && (versionParts[1] ?? 0) >= 5));
    return {
      'authenticated': account != null,
      'setupRequired': setupRequired,
      'needsUser': false,
      if (account != null && !account.legacy)
        'user': {
          'id': 2,
          'username': account.username,
          if (is45) 'role': account.role,
        },
      'version': version,
      'features': {'rag': ragEnabled, 'calendar': false},
      if (is45) 'archive': setupRequired ? null : _archive(),
      'login': {'password': true, 'sso': null},
    };
  }

  Map<String, Object?> _archive() => switch (archiveMode) {
    FakeArchiveMode.builtin => {
      'mode': 'builtin',
      'label': 'Archive',
      'capabilities': {
        'upload': 'native',
        'intakeChannels': ['folder', 'mail', 'webdav'],
        'fileVersions': true,
        'libraries': true,
        'fullChangeLog': true,
        'trash': 'native',
        'externalLink': false,
        'manageMetadata': true,
      },
      'trashUrl': null,
    },
    FakeArchiveMode.paperless => {
      'mode': 'paperless',
      'label': 'Paperless-ngx',
      'capabilities': {
        'upload': 'forward',
        'intakeChannels': <String>[],
        'fileVersions': false,
        'libraries': false,
        'fullChangeLog': false,
        'trash': 'external',
        'externalLink': true,
        'manageMetadata': true,
      },
      'trashUrl': 'https://paperless.example/trash',
    },
  };

  static final Map<String, _Route> _routes = {
    'GET /api/documents': _Route('read', (fake, options) {
      final library = fake.archiveMode == FakeArchiveMode.builtin ? 1 : null;
      final query = options.uri.queryParameters;
      final limit = (int.tryParse(query['limit'] ?? '') ?? 25).clamp(1, 250);
      // Opaque to the app; the real cursors are base64 JSON or `p<page>`.
      final cursor = query['cursor'];
      final start = cursor == null
          ? 0
          : int.tryParse(cursor.startsWith('fc') ? cursor.substring(2) : '');
      if (start == null || start > fake.documents.length) {
        return _json(400, {
          'error': 'Invalid cursor',
          'code': 'invalid_cursor',
        });
      }
      final end = (start + limit).clamp(0, fake.documents.length);
      return _json(200, {
        'count': query['count'] == 'false' ? null : fake.documents.length,
        'results': [
          for (final document in fake.documents.sublist(start, end))
            {
              'id': document.id,
              'title': document.title,
              'created': '2026-10-03',
              'correspondent': 3,
              'document_type': 1,
              'tags': [5, 7],
              'added': '2026-10-04T08:12:00.000Z',
              'modified': '2026-10-04T08:15:21.000Z',
              'original_file_name': 'scan_0042.pdf',
              'mime_type': 'application/pdf',
              'page_count': 2,
              'archive_serial_number': null,
              'storage_path': null,
              'owner': null,
              'library_id': library,
              'custom_fields': [],
              'status': 'processed',
            },
        ],
        'nextCursor': end < fake.documents.length ? 'fc$end' : null,
      });
    }),
    'GET /api/libraries': _Route('read', (fake, options) {
      if (fake.archiveMode == FakeArchiveMode.paperless) {
        return _json(409, {
          'error': 'Libraries is not supported by this archive backend',
          'code': 'not_supported_by_backend',
        });
      }
      return _json(200, [
        for (final library in fake.libraries)
          {
            'id': library.id,
            'name': library.name,
            'description': '',
            'role': library.role,
            'documents': 0,
            'settings': <String, Object?>{},
            'createdAt': 1767225600000,
          },
      ]);
    }),
    'POST /api/rag/search': _Route('chat', (fake, options) {
      final body = options.data;
      final hasQuery = body is Map && body['query'] is String;
      if (!hasQuery) {
        return _json(400, {'error': 'Invalid request: body/query Required'});
      }
      if (!fake.ragEnabled) {
        return _json(409, {
          'error': 'The document chat (RAG) is disabled in the settings',
        });
      }
      return _json(200, {'results': []});
    }),
    'GET /api/api-keys': _Route('admin', adminOnly: true, (fake, options) {
      return _json(200, <Object?>[]);
    }),
    'POST /api/documents/upload': _Route('upload', (fake, options) {
      return _json(400, {'error': 'Send the files as multipart/form-data'});
    }),
  };

  static ResponseBody _json(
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

  static ResponseBody _html(int status, String body) => ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: ['text/html; charset=utf-8'],
    },
  );
}

class _Route {
  const _Route(this.scope, this.handle, {this.adminOnly = false});

  final String scope;

  /// Members get 403 `admin_required` (checked before the scope).
  final bool adminOnly;
  final ResponseBody Function(FakeInstance fake, RequestOptions options) handle;
}
