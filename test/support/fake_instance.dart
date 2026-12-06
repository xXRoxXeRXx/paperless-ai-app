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

/// What `POST /api/documents/upload` of a Built-in [FakeInstance] does with
/// one file. Companion Mode always forwards.
enum FakeUploadOutcome { stored, duplicate, rejected, failed }

/// One upload a [FakeInstance] received: the file and the form fields.
class FakeUpload {
  const FakeUpload({
    required this.fileName,
    required this.contentType,
    required this.length,
    required this.fields,
    required this.idempotencyKey,
  });

  final String fileName;
  final String? contentType;
  final int length;

  /// The form fields besides the file; repeated fields keep every value.
  final Map<String, List<String>> fields;
  final String? idempotencyKey;
}

/// One API Key known to a [FakeInstance].
class FakeApiKey {
  const FakeApiKey({
    this.scopes = allScopes,
    this.username = 'anna',
    this.displayName,
    this.hasAvatar = false,
    this.role = 'member',
    this.rateLimited = false,
    this.retryAfterSeconds = 12,
    this.libraryIds,
  }) : legacy = false;

  /// The pre-4.5 global key: admin with every scope, no `user` in session.
  const FakeApiKey.legacy()
    : scopes = allScopes,
      username = '',
      displayName = null,
      hasAvatar = false,
      role = 'admin',
      rateLimited = false,
      retryAfterSeconds = 12,
      libraryIds = null,
      legacy = true;

  static const allScopes = {
    'read', 'write', 'delete', 'metadata', 'upload', 'chat', 'mcp', //
    'webhook', 'admin',
  };

  final Set<String> scopes;
  final String username;

  /// The user's display name (Paperless-AI 4.8+); null when none is set.
  final String? displayName;

  /// Whether the user has a profile picture (Paperless-AI 4.8+): the
  /// session then names its `avatarUrl`, which serves [avatarBytes].
  final bool hasAvatar;
  final String role;
  final bool legacy;

  /// When true every counted request returns 429 with `Retry-After`.
  final bool rateLimited;
  final int retryAfterSeconds;

  /// Built-in Archive: the Libraries the key is limited to; null means
  /// every Library of the user.
  final Set<int>? libraryIds;

  FakeApiKey copyWith({Set<String>? scopes, bool? rateLimited}) => FakeApiKey(
    scopes: scopes ?? this.scopes,
    username: username,
    displayName: displayName,
    hasAvatar: hasAvatar,
    role: role,
    rateLimited: rateLimited ?? this.rateLimited,
    retryAfterSeconds: retryAfterSeconds,
    libraryIds: libraryIds,
  );
}

/// One date `GET /api/calendar` of a [FakeInstance] lists.
class FakeCalendarEvent {
  const FakeCalendarEvent(
    this.id, {
    required this.title,
    required this.date,
    this.documentId = 42,
    this.documentTitle = 'Invoice ACME 2026-10',
    this.time,
    this.kind = 'due',
  });

  final int id;
  final String title;

  /// `YYYY-MM-DD`.
  final String date;
  final int documentId;
  final String? documentTitle;

  /// `HH:MM` or null for all day.
  final String? time;

  /// `appointment`, `due`, `deadline`, `expiry` or `other`.
  final String kind;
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
///
/// The defaults match the default [FakeInstance.tags],
/// [FakeInstance.correspondents] and [FakeInstance.documentTypes].
class FakeDocument {
  const FakeDocument(
    this.id, {
    String? title,
    this.created = '2026-10-03',
    this.added = '2026-10-04T08:12:00.000Z',
    this.correspondent = 3,
    this.documentType = 1,
    this.tags = const [5, 7],
    this.mimeType = 'application/pdf',
    this.pageCount = 2,
    this.status = 'processed',
    this.libraryId,
    this.snippet,
    this.hasThumbnail = true,
    this.content,
    this.hasArchive = false,
    this.customFields = const {},
    String? originalFileName,
  }) : title = title ?? 'Document $id',
       originalFileName = originalFileName ?? 'scan_$id.pdf';

  final int id;
  final String title;

  /// `YYYY-MM-DD` or null.
  final String? created;

  /// ISO timestamp or null.
  final String? added;
  final int? correspondent;
  final int? documentType;
  final List<int> tags;
  final String mimeType;
  final int? pageCount;

  /// Processing Status: `processed`, `failed`, `skipped` or null.
  final String? status;

  /// The Library in the Built-in Archive. Null means Library 1 there; it is
  /// always null in Companion Mode.
  final int? libraryId;

  /// Search passage with `<mark>` highlights, sent only when set.
  final String? snippet;

  /// False answers `/thumb` with 404.
  final bool hasThumbnail;

  /// Extracted document text returned by `GET /api/documents/<id>`.
  final String? content;

  /// The name of the uploaded file.
  final String originalFileName;

  /// `has_archive`: an archived PDF exists beside the original file.
  final bool hasArchive;

  /// `custom_fields` of the detail: raw values by Custom Field id, in this
  /// order.
  final Map<int, Object?> customFields;

  /// This Document with the given metadata changed, as an edit leaves it.
  FakeDocument edited({
    String? title,
    String? created,
    Object? correspondent = keep,
    Object? documentType = keep,
    List<int>? tags,
    int? libraryId,
  }) => FakeDocument(
    id,
    title: title ?? this.title,
    created: created ?? this.created,
    added: added,
    correspondent: identical(correspondent, keep)
        ? this.correspondent
        : correspondent as int?,
    documentType: identical(documentType, keep)
        ? this.documentType
        : documentType as int?,
    tags: tags ?? this.tags,
    mimeType: mimeType,
    pageCount: pageCount,
    status: status,
    libraryId: libraryId ?? this.libraryId,
    snippet: snippet,
    hasThumbnail: hasThumbnail,
    content: content,
    hasArchive: hasArchive,
    customFields: customFields,
    originalFileName: originalFileName,
  );

  /// The default of [edited]'s nullable arguments: keeps the value.
  static const keep = Object();

  FakeDocument withStatus(String? status) => FakeDocument(
    id,
    title: title,
    created: created,
    added: added,
    correspondent: correspondent,
    documentType: documentType,
    tags: tags,
    mimeType: mimeType,
    pageCount: pageCount,
    status: status,
    libraryId: libraryId,
    snippet: snippet,
    hasThumbnail: hasThumbnail,
    content: content,
    hasArchive: hasArchive,
    customFields: customFields,
    originalFileName: originalFileName,
  );
}

/// One trashed Document of a [FakeInstance], listed by `GET /api/trash`.
class FakeTrashedDocument {
  const FakeTrashedDocument(
    this.document, {
    required this.deletedAt,
    this.deletedBy,
    this.purgeAt,
  });

  final FakeDocument document;

  /// Epoch milliseconds when the Document was moved to Trash.
  final int deletedAt;

  /// Username of who deleted it, or null.
  final String? deletedBy;

  /// Epoch milliseconds when the Instance will purge it automatically, or null.
  final int? purgeAt;
}

/// One result of the semantic search `POST /api/rag/search` of a
/// [FakeInstance] (a `RagSource`). Names, not ids, like the real server.
class FakeSemanticSource {
  const FakeSemanticSource(
    this.documentId, {
    required this.title,
    required this.score,
    this.snippet = '',
    this.correspondent,
    this.documentType,
    this.created = '2026-10-03',
    this.tags = const [],
    this.page,
  });

  final int documentId;
  final String title;

  /// Relevance; higher is more relevant.
  final double score;
  final String snippet;
  final String? correspondent;
  final String? documentType;
  final String? created;
  final List<String> tags;
  final int? page;
}

/// A tag, correspondent or document type of a [FakeInstance], listed by
/// `GET /api/metadata`.
class FakeMetadataItem {
  const FakeMetadataItem(
    this.id,
    this.name, {
    this.documentCount = 0,
    this.libraryId,
    this.color,
  });

  final int id;
  final String name;
  final int documentCount;

  /// Sent in the Built-in Archive only.
  final int? libraryId;

  /// Tags only, for example `#a6cee3`.
  final String? color;
}

/// A Custom Field definition of a [FakeInstance], listed by
/// `GET /api/metadata` with the `extra_data` the Instance sends.
class FakeCustomField {
  const FakeCustomField(
    this.id,
    this.name,
    this.dataType, {
    this.defaultCurrency,
    this.selectOptions = const [],
    this.libraryId,
  });

  final int id;
  final String name;
  final String dataType;
  final String? defaultCurrency;

  /// `{id, label}` maps, or plain strings as older Paperless-ngx sends.
  final List<Object> selectOptions;

  /// Sent in the Built-in Archive only.
  final int? libraryId;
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
    this.version = '4.8.0',
    this.archiveMode = FakeArchiveMode.builtin,
    this.ragEnabled = true,
    this.calendarEnabled = false,
    this.setupRequired = false,
    Map<String, FakeApiKey>? keys,
  }) : keys = keys ?? {validKey: const FakeApiKey()};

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

  /// When true, `GET /api/documents/facets` marks counts as approximate
  /// (Companion Mode on large archives).
  bool facetsApproximate = false;

  /// The Documents `GET /api/documents` lists, in this order, cursor-paged.
  List<FakeDocument> documents = const [
    FakeDocument(42, title: 'Invoice ACME 2026-10'),
  ];

  /// Tags `GET /api/metadata` lists.
  List<FakeMetadataItem> tags = const [
    FakeMetadataItem(5, 'Invoice', color: '#a6cee3'),
    FakeMetadataItem(7, 'Tax', color: '#1f78b4'),
  ];

  /// Correspondents `GET /api/metadata` lists.
  List<FakeMetadataItem> correspondents = const [
    FakeMetadataItem(3, 'ACME Corp'),
  ];

  /// Document types `GET /api/metadata` lists.
  List<FakeMetadataItem> documentTypes = const [FakeMetadataItem(1, 'Bill')];

  /// Custom Field definitions `GET /api/metadata` lists.
  List<FakeCustomField> customFields = const [];

  /// The passages `POST /api/rag/search` finds for any query. Answered
  /// most relevant (highest [FakeSemanticSource.score]) first, like the
  /// real Instance, whatever order they have here.
  List<FakeSemanticSource> semanticSources = const [];

  /// What `POST /api/rag/chat` streams after its checks: raw server-sent
  /// event text, one network chunk per entry (build entries with [FakeSse]).
  /// The stream closes after the last chunk. Ignored while [chatStream] is
  /// set.
  List<String> chatChunks = [
    FakeSse.status('Searching documents…'),
    FakeSse.sources(const []),
    FakeSse.delta('No Document mentions that.'),
    FakeSse.done(),
  ];

  /// When set, `POST /api/rag/chat` streams whatever the test adds here,
  /// and ends when the test closes it. Lets a test check the screen in the
  /// middle of an answer.
  StreamController<String>? chatStream;

  /// What `POST /api/chat/document/:id` streams for a Document that
  /// exists, one network chunk per entry. Document Chat sends no Sources.
  /// Ignored while [chatStream] is set.
  List<String> documentChatChunks = [
    FakeSse.delta('The Document does not say.'),
    FakeSse.done(),
  ];

  /// False makes `POST /api/rag/chat` answer 409 `not_configured`, like an
  /// Instance without an AI provider. Document Chat reports it as an error
  /// event inside the stream instead, as the Instance does.
  bool aiConfigured = true;

  /// How many chat streams the app closed before they ended (stop button).
  int chatCancellations = 0;

  /// Bytes `GET /api/documents/download` streams when [zipDownloadStream] is
  /// null. Defaults to a valid empty ZIP archive (22-byte EOCD record).
  Uint8List zipDownloadBytes = Uint8List.fromList(const [
    0x50,
    0x4B,
    0x05,
    0x06,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ]);

  /// Suggested filename sent in `Content-Disposition` for ZIP downloads.
  String zipDownloadFileName = 'documents-2026-12-01.zip';

  /// When set, `GET /api/documents/download` streams whatever chunks the test
  /// adds here, and ends when the test closes it.
  StreamController<Uint8List>? zipDownloadStream;

  /// How many ZIP download streams the app cancelled before completion.
  int zipDownloadCancellations = 0;

  /// The correspondent names `GET /api/rag/filters` offers for Archive
  /// Chat filters.
  List<String> chatFilterCorrespondents = ['City Power', 'City Water'];

  /// The document type names `GET /api/rag/filters` offers.
  List<String> chatFilterDocumentTypes = ['Bill', 'Contract'];

  /// Whether the Built-in Archive reports Libraries at all.
  bool builtinHasLibraries = true;

  /// Whether `archive.capabilities.manageMetadata` is true.
  bool manageMetadata = true;

  /// `archive.shareLinks` (Paperless-AI 4.8.1+); null leaves it out, as
  /// 4.8.0 does. Creating a Share Link needs it true.
  bool? shareLinks;

  /// `archive.shareLinkList` (Paperless-AI 4.9.0+); null leaves it out, as
  /// 4.8.x does. Listing Share Links across all Documents needs it true.
  bool? shareLinkList;

  /// The Share Links of all Documents, as `ShareLinkInfo` JSON, newest
  /// first, as `GET /api/documents/<id>/share-links` lists them.
  List<Map<String, Object?>> shareLinkRecords = [];

  /// The bodies of `POST /api/documents/<id>/share-links`, in order.
  final List<Object?> shareLinkRequests = [];

  /// The bodies of `PATCH /api/documents/<id>`, in order.
  final List<Object?> documentEditRequests = [];

  /// The `edit` objects of `POST /api/documents/bulk` with `action: edit`,
  /// in order.
  final List<Object?> bulkEditRequests = [];

  /// Document ids whose change fails with an error message in a bulk edit.
  Set<int> failEditIds = {};

  /// The clock behind `createdAt` and `expiresAt` of new Share Links.
  DateTime shareLinkNow = DateTime.utc(2026, 12, 1, 9);

  int _nextShareLinkId = 1;

  /// The notes per Document id, newest first, as
  /// `GET /api/documents/<id>/notes` lists them.
  Map<int, List<Map<String, Object?>>> noteRecords = {};

  /// The bodies of `POST /api/documents/<id>/notes`, in order.
  final List<Object?> noteRequests = [];

  /// The clock behind `createdAt` of new notes.
  DateTime noteNow = DateTime.utc(2026, 12, 1, 9);

  int _nextNoteId = 1;

  int _nextMetadataId = 100;

  /// The Libraries `GET /api/libraries` lists (Built-in Archive only).
  List<FakeLibrary> libraries = const [
    FakeLibrary(id: 1, name: 'Household', role: 'editor'),
    FakeLibrary(id: 3, name: 'Family', role: 'viewer'),
  ];

  String version;
  FakeArchiveMode archiveMode;
  bool ragEnabled;

  /// `features.calendar`: the Instance looks for dates in Documents.
  bool calendarEnabled;

  /// The dates `GET /api/calendar` lists, filtered by `from` and `to`
  /// and sorted by day like the real Instance.
  List<FakeCalendarEvent> calendarEvents = const [];
  bool setupRequired;
  final Map<String, FakeApiKey> keys;

  /// Credentials accepted by `POST /api/auth/token`.
  String signInUsername = validUsername;
  String signInPassword = validPassword;

  /// False disables password sign-in (`login.password: false` and 403
  /// `password_login_disabled` on `POST /api/auth/token`).
  bool passwordLoginEnabled = true;

  /// When true, `POST /api/auth/token` answers HTTP 429.
  bool signInRateLimited = false;

  /// Optional `Retry-After` seconds sent when [signInRateLimited] is true.
  int? signInRetryAfterSeconds;

  /// When true, `POST /api/auth/token` with username/password returns a 2FA
  /// challenge `{ twoFactor: true, ticket }` instead of issuing an API Key
  /// immediately.
  bool twoFactorRequired = false;

  /// Two-factor verification code accepted for pending 2FA tickets.
  String twoFactorCode = validTwoFactorCode;

  /// When true, submitting a 2FA ticket responds as expired.
  bool twoFactorTicketExpired = false;

  /// When true, submitting a 2FA ticket responds as locked out.
  bool twoFactorLocked = false;

  /// Optional maximum failed 2FA attempts before locking the ticket.
  int? twoFactorMaxAttempts;

  /// Scopes granted to API Keys issued by `POST /api/auth/token` (default app
  /// scopes in Paperless-AI v4.8.0).
  Set<String> issuedKeyScopes = const {
    'read',
    'write',
    'delete',
    'metadata',
    'upload',
    'chat',
  };

  int _nextIssuedKey = 1;
  int _nextTwoFactorTicket = 1;
  final Map<String, _PendingTwoFactor> _pendingTwoFactorTickets = {};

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

  /// Lets a test fail single requests: return an HTTP status (for example
  /// 500) to answer [request] with, or null to answer it normally. Runs
  /// after auth and scope checks.
  int? Function(RequestOptions request)? failRequest;

  /// Lets a test hold single answers, like a page still on its way: return
  /// a future to deliver the answer to [request] (made from the Instance's
  /// state when asked) only once it completes, or null to deliver it at
  /// once. Runs after [failRequest].
  Future<void>? Function(RequestOptions request)? holdRequest;

  /// The thumbnail `GET /api/documents/<id>/thumb` answers: a valid 1x1 PNG
  /// followed by the id, so every Document's bytes differ.
  /// The profile picture `GET /api/users/<id>/avatar` answers: a valid
  /// 1x1 PNG.
  static Uint8List get avatarBytes => base64Decode(_onePixelPng);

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

  /// Every request the app sent, in order.
  final List<RequestOptions> requests = [];

  /// Documents currently in the Built-in Archive's Trash.
  List<FakeTrashedDocument> trashedDocuments = [];

  /// Document ids whose restore fails with an error message in bulk restore.
  Set<int> failRestoreIds = {};

  /// Document ids whose purge fails with an error message in `/api/trash/purge`.
  Set<int> failPurgeIds = {};

  /// What `POST /api/documents/upload` does with a file of the Built-in
  /// Archive, by file name. Stored files become new [documents].
  FakeUploadOutcome Function(String fileName) uploadOutcome = (_) =>
      FakeUploadOutcome.stored;

  /// The Processing Status a newly stored Document starts with; null is
  /// pending. Move it on with [setStatus].
  String? uploadedStatus;

  /// When set, `POST /api/documents/upload` answers only once it completes,
  /// after the file has been received (so the app saw its progress).
  Completer<void>? uploadGate;

  /// When true, the next upload is stored (or forwarded) but the answer is
  /// lost on the way back, like a connection that drops. Resets itself.
  bool loseNextUploadAnswer = false;

  /// Every upload the Instance received, in order (retries included).
  final List<FakeUpload> uploads = [];

  /// The first result given per `Idempotency-Key` and file: a repeat is
  /// answered from it instead of storing the file again.
  final Map<String, Map<String, Object?>> _idempotentResults = {};
  int _nextDocumentId = 1000;
  int _nextTaskId = 1;

  /// Sets the Processing Status of Document [id] (null is pending).
  void setStatus(int id, String? status) {
    documents = [
      for (final d in documents) d.id == id ? d.withStatus(status) : d,
    ];
  }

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
    await holdRequest?.call(options);
    return answer;
  }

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
          'displayName': account.displayName,
          'avatarUrl': account.hasAvatar
              ? '/api/users/2/avatar?v=0123456789ab'
              : null,
          if (is45) 'role': account.role,
        },
      'version': version,
      'features': {'rag': ragEnabled, 'calendar': calendarEnabled},
      if (is45) 'archive': setupRequired ? null : _archive(),
      'login': {'password': passwordLoginEnabled, 'sso': null},
    };
  }

  ResponseBody _handleAuthToken(RequestOptions options) {
    if (signInRateLimited) {
      final s = signInRetryAfterSeconds;
      return _json(
        429,
        {
          'error': s != null
              ? 'Too many sign-in attempts – try again in $s s'
              : 'Too many sign-in attempts',
          'code': 'rate_limited',
        },
        headers: {
          if (s != null) 'retry-after': ['$s'],
        },
      );
    }
    final body = options.data;
    if (body is! Map) {
      return _json(400, {'error': 'Invalid request body'});
    }
    if (body.containsKey('ticket')) {
      return _handleTwoFactorVerification(body);
    }
    if (!passwordLoginEnabled) {
      return _json(403, {
        'error': 'Password sign-in is disabled on this Instance',
        'code': 'password_login_disabled',
      });
    }
    final username = body['username'];
    final password = body['password'];
    final deviceName = body['deviceName'];
    if (username is! String ||
        password is! String ||
        username != signInUsername ||
        password != signInPassword) {
      return _json(401, {
        'error': 'Invalid username or password',
        'code': 'invalid_credentials',
      });
    }
    if (twoFactorRequired) {
      final ticket = '2fa_ticket_${_nextTwoFactorTicket++}_s3cret';
      _pendingTwoFactorTickets[ticket] = _PendingTwoFactor(
        username: username,
        deviceName: deviceName is String && deviceName.isNotEmpty
            ? deviceName
            : 'Mobile',
      );
      return _json(200, {'twoFactor': true, 'ticket': ticket});
    }
    return _issueAppKey(
      username: username,
      deviceName: deviceName is String && deviceName.isNotEmpty
          ? deviceName
          : 'Mobile',
    );
  }

  ResponseBody _handleTwoFactorVerification(Map<Object?, Object?> body) {
    if (twoFactorLocked) {
      return _json(423, {
        'error': 'Too many failed two-factor attempts',
        'code': 'two_factor_locked',
      });
    }
    if (twoFactorTicketExpired) {
      return _json(401, {
        'error': 'Two-factor ticket has expired',
        'code': 'two_factor_ticket_expired',
      });
    }
    final ticket = body['ticket'];
    final code = body['code'];
    final pending = ticket is String ? _pendingTwoFactorTickets[ticket] : null;
    if (pending == null) {
      return _json(401, {
        'error': 'Two-factor ticket has expired',
        'code': 'two_factor_ticket_expired',
      });
    }
    if (code is! String || code != twoFactorCode) {
      pending.failedAttempts++;
      if (twoFactorMaxAttempts != null &&
          pending.failedAttempts >= twoFactorMaxAttempts!) {
        _pendingTwoFactorTickets.remove(ticket);
        return _json(423, {
          'error': 'Too many failed two-factor attempts',
          'code': 'two_factor_locked',
        });
      }
      return _json(401, {
        'error': 'Invalid two-factor code',
        'code': 'invalid_2fa_code',
      });
    }
    _pendingTwoFactorTickets.remove(ticket);
    return _issueAppKey(
      username: pending.username,
      deviceName: pending.deviceName,
    );
  }

  ResponseBody _issueAppKey({
    required String username,
    required String deviceName,
  }) {
    final issuedKey = 'pai_app${_nextIssuedKey++}_S3cretS3cretS3cretS3cret';
    keys[issuedKey] = FakeApiKey(scopes: issuedKeyScopes, username: username);
    return _json(201, {
      'token': issuedKey,
      'name': 'App: $deviceName',
      'scopes': issuedKeyScopes.toList(),
    });
  }

  Map<String, Object?> _archive() => switch (archiveMode) {
    FakeArchiveMode.builtin => {
      'mode': 'builtin',
      'label': 'Archive',
      'capabilities': {
        'upload': 'native',
        'intakeChannels': ['folder', 'mail', 'webdav'],
        'fileVersions': true,
        'libraries': builtinHasLibraries,
        'fullChangeLog': true,
        'trash': 'native',
        'externalLink': false,
        'manageMetadata': manageMetadata,
      },
      'trashUrl': null,
      'shareLinks': ?shareLinks,
      'shareLinkList': ?shareLinkList,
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
        'manageMetadata': manageMetadata,
      },
      'trashUrl': 'https://paperless.example/trash',
      'shareLinks': ?shareLinks,
      'shareLinkList': ?shareLinkList,
    },
  };

  /// Routes by method and path pattern; path parameters are regex groups
  /// handed to the handler.
  static final List<_Route> _routes = [
    _Route('DELETE', r'/api/auth/token', null, (fake, options, _) {
      final key = _presentedKey(options);
      if (key != null) fake.keys.remove(key);
      return _json(200, {'ok': true});
    }),
    _Route('GET', r'/api/documents', 'read', (fake, options, _) {
      return fake._listDocuments(options.uri.queryParameters);
    }),
    _Route('GET', r'/api/documents/facets', 'read', (fake, options, _) {
      return fake._facets(options.uri.queryParameters);
    }),
    _Route('GET', r'/api/documents/download', 'read', (fake, options, _) {
      final idsParam = options.uri.queryParameters['ids'];
      if (idsParam == null || idsParam.isEmpty) {
        return _json(400, {
          'error': 'Choose the documents: ids, or the filters of the list',
        });
      }
      final ids = idsParam.split(',').toSet();
      if (ids.length > 1000) {
        return _json(400, {
          'error': 'At most 1000 documents can be downloaded at once',
        });
      }
      final source =
          fake.zipDownloadStream?.stream ??
          Stream<Uint8List>.value(fake.zipDownloadBytes);
      return fake._zipStream(source);
    }),
    _Route('GET', r'/api/documents/(\d+)', 'read', (fake, options, m) {
      final document = fake._document(int.parse(m.group(1)!));
      if (document == null) {
        return _json(404, {'error': 'Document not found'});
      }
      return _json(200, {
        ...fake._row(document, searched: false),
        'content': document.content,
        'has_archive': document.hasArchive,
        if (fake.archiveMode == FakeArchiveMode.builtin)
          'note_count': fake.noteRecords[document.id]?.length ?? 0,
        'url': '/documents/${document.id}',
        'role': null,
      });
    }),
    _Route('GET', r'/api/documents/(\d+)/notes', 'read', (fake, options, m) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
      }
      final id = int.parse(m.group(1)!);
      if (fake._document(id) == null) {
        return _json(404, {'error': 'Document not found'});
      }
      return _json(200, fake.noteRecords[id] ?? const <Map<String, Object?>>[]);
    }),
    _Route('POST', r'/api/documents/(\d+)/notes', 'write', (fake, options, m) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
      }
      final id = int.parse(m.group(1)!);
      final document = fake._document(id);
      if (document == null) {
        return _json(404, {'error': 'Document not found'});
      }
      if (!fake._canEditMetadataLibrary(options, fake._libraryOf(document))) {
        return _json(403, {'error': 'Forbidden'});
      }
      final body = options.data;
      fake.noteRequests.add(body);
      if (body is! Map) return _json(400, {'error': 'Invalid body'});
      final rawText = body['text'];
      final text = rawText is String ? rawText.trim() : '';
      if (text.isEmpty) {
        return _json(400, {
          'error': 'Note cannot be empty',
          'code': 'empty_note',
        });
      }
      final key = fake.keys[_presentedKey(options)];
      final author = key?.displayName ?? key?.username ?? 'anna';
      final note = <String, Object?>{
        'id': fake._nextNoteId++,
        'text': text,
        'createdAt': fake.noteNow.millisecondsSinceEpoch,
        if (key != null && !key.legacy)
          'user': {
            'id': 1,
            'username': key.username,
            if (key.displayName != null) 'displayName': key.displayName,
          },
        'author': author,
        'canDelete': true,
      };
      final updated = [note, ...?fake.noteRecords[id]];
      fake.noteRecords[id] = updated;
      return _json(201, updated);
    }),
    _Route('DELETE', r'/api/documents/(\d+)/notes/(\d+)', 'write', (
      fake,
      options,
      m,
    ) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(501, {'error': 'Not supported', 'code': 'notSupported'});
      }
      final docId = int.parse(m.group(1)!);
      final noteId = int.parse(m.group(2)!);
      if (fake._document(docId) == null) {
        return _json(404, {'error': 'Document not found'});
      }
      final notes = fake.noteRecords[docId] ?? const <Map<String, Object?>>[];
      final existing = notes.where((n) => n['id'] == noteId).firstOrNull;
      if (existing == null) {
        return _json(404, {'error': 'Note not found'});
      }
      if (existing['canDelete'] != true) {
        return _json(403, {'error': 'Forbidden'});
      }
      fake.noteRecords[docId] = [
        for (final n in notes)
          if (n['id'] != noteId) n,
      ];
      return _json(200, {'ok': true});
    }),
    _Route('GET', r'/api/share-links', 'read', (fake, options, _) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(409, {'error': 'Share links need the built-in archive'});
      }
      final query = options.uri.queryParameters;
      final expiredParam = query['expired'];
      final libraryFilter = int.tryParse(query['libraryId'] ?? '');
      final matching = <Map<String, Object?>>[];
      for (final link in fake.shareLinkRecords) {
        final docId = link['documentId'];
        if (docId is! int) continue;
        final doc = fake._document(docId);
        if (doc == null) continue;
        final libId = link['libraryId'] as int? ?? fake._libraryOf(doc);
        if (!fake._canEditMetadataLibrary(options, libId)) continue;
        if (expiredParam == 'true' && link['expired'] != true) continue;
        if (expiredParam == 'false' && link['expired'] == true) continue;
        if (libraryFilter != null && libId != libraryFilter) continue;
        matching.add({
          ...link,
          'documentTitle': link['documentTitle'] ?? doc.title,
          'libraryId': ?libId,
        });
      }
      final limit = (int.tryParse(query['limit'] ?? '') ?? 25).clamp(1, 250);
      final start = int.tryParse(query['cursor'] ?? '') ?? 0;
      final end = (start + limit).clamp(0, matching.length);
      final page = start >= matching.length
          ? const <Map<String, Object?>>[]
          : matching.sublist(start, end);
      return _json(200, {
        'count': matching.length,
        'results': page,
        'nextCursor': end < matching.length ? '$end' : null,
      });
    }),
    _Route('GET', r'/api/documents/(\d+)/share-links', 'read', (
      fake,
      options,
      m,
    ) {
      final denied = fake._shareLinkAccess(options, int.parse(m.group(1)!));
      if (denied != null) return denied;
      final id = int.parse(m.group(1)!);
      return _json(200, [
        for (final link in fake.shareLinkRecords)
          if (link['documentId'] == id) link,
      ]);
    }),
    _Route('POST', r'/api/documents/(\d+)/share-links', 'write', (
      fake,
      options,
      m,
    ) {
      final id = int.parse(m.group(1)!);
      final denied = fake._shareLinkAccess(options, id);
      if (denied != null) return denied;
      if (fake.shareLinks != true) {
        return _json(403, {
          'error': 'Share links are switched off',
          'code': 'share_links_off',
        });
      }
      final body = options.data;
      fake.shareLinkRequests.add(body);
      if (body is! Map) return _json(400, {'error': 'Invalid body'});
      final days = body['expiresInDays'];
      final at = body['expiresAt'];
      if ((days != null && at != null) ||
          (days != null && (days is! int || days < 1 || days > 3650))) {
        return _json(400, {'error': 'Invalid expiry', 'code': 'bad_expiry'});
      }
      final now = fake.shareLinkNow.millisecondsSinceEpoch;
      final linkId = fake._nextShareLinkId++;
      final link = <String, Object?>{
        'id': linkId,
        'documentId': id,
        'url': '${FakeInstance.baseUrl}/share/slug$linkId',
        'createdAt': now,
        'createdBy': fake.keys[_presentedKey(options)]?.username,
        'expiresAt': days is int ? now + days * 86400000 : at,
        'expired': false,
        'fileVersion': body['fileVersion'] ?? 'archive',
        'downloads': 0,
        'lastAccessAt': null,
      };
      fake.shareLinkRecords = [link, ...fake.shareLinkRecords];
      return _json(201, link);
    }),
    _Route('DELETE', r'/api/share-links/(\d+)', 'write', (fake, options, m) {
      final id = int.parse(m.group(1)!);
      final link = fake.shareLinkRecords
          .where((l) => l['id'] == id)
          .firstOrNull;
      if (link == null) return _json(404, {'error': 'Share link not found'});
      final denied = fake._shareLinkAccess(options, link['documentId']! as int);
      if (denied != null) return denied;
      fake.shareLinkRecords = [
        for (final l in fake.shareLinkRecords)
          if (l['id'] != id) l,
      ];
      return _json(200, {'ok': true});
    }),
    _Route('GET', r'/api/trash', 'read', (fake, options, _) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(409, {
          'error': 'The trash is not supported by this backend',
          'code': 'not_supported_by_backend',
        });
      }
      final limit =
          int.tryParse(options.uri.queryParameters['limit'] ?? '') ?? 100;
      final items = fake.trashedDocuments.take(limit).toList();
      return _json(200, [
        for (final t in items)
          {
            ...fake._row(t.document, searched: false),
            'deletedAt': t.deletedAt,
            'deletedBy': t.deletedBy,
            'purgeAt': t.purgeAt,
          },
      ]);
    }),
    _Route('POST', r'/api/trash/purge', 'delete', (fake, options, _) {
      if (fake.archiveMode != FakeArchiveMode.builtin) {
        return _json(409, {
          'error': 'The trash is not supported by this backend',
          'code': 'not_supported_by_backend',
        });
      }
      final body = options.data;
      if (body is! Map ||
          body['ids'] is! List ||
          (body['ids'] as List).isEmpty) {
        return _json(400, {'error': 'ids required'});
      }
      final ids = [
        for (final id in body['ids'] as List)
          if (id is int) id,
      ];
      var purged = 0;
      final failed = <Map<String, Object?>>[];
      for (final id in ids) {
        final exists = fake.trashedDocuments.any((t) => t.document.id == id);
        if (!exists) {
          failed.add({'id': id, 'error': 'Document not found in trash'});
          continue;
        }
        if (fake.failPurgeIds.contains(id)) {
          failed.add({
            'id': id,
            'error': 'Only library owners can empty the trash',
          });
          continue;
        }
        fake.trashedDocuments = [
          for (final t in fake.trashedDocuments)
            if (t.document.id != id) t,
        ];
        purged++;
      }
      return _json(200, {'purged': purged, 'failed': failed});
    }),
    _Route('POST', r'/api/documents/bulk', 'write', (fake, options, _) {
      final body = options.data;
      if (body is! Map || body['action'] is! String) {
        return _json(400, {'error': 'Invalid bulk request'});
      }
      if (body['action'] == 'restore') {
        if (fake.archiveMode != FakeArchiveMode.builtin) {
          return _json(409, {
            'error': 'Restoring documents is not supported by this backend',
            'code': 'not_supported_by_backend',
          });
        }
        final rawIds = body['ids'];
        if (rawIds is! List || rawIds.isEmpty) {
          return _json(400, {'error': 'ids required'});
        }
        final ids = [
          for (final id in rawIds)
            if (id is int) id,
        ];
        var ok = 0;
        final failed = <Map<String, Object?>>[];
        for (final id in ids) {
          final trashed = fake.trashedDocuments
              .where((t) => t.document.id == id)
              .firstOrNull;
          if (trashed == null) {
            failed.add({'id': id, 'error': 'Document not found'});
            continue;
          }
          if (fake.failRestoreIds.contains(id)) {
            failed.add({'id': id, 'error': 'Not allowed to restore document'});
            continue;
          }
          fake.trashedDocuments = [
            for (final t in fake.trashedDocuments)
              if (t.document.id != id) t,
          ];
          fake.documents = [trashed.document, ...fake.documents];
          ok++;
        }
        return _json(200, {'ok': ok, 'failed': failed});
      }
      if (body['action'] == 'edit') return fake._bulkEdit(options, body);
      return _json(400, {'error': 'Unsupported bulk action'});
    }),
    _Route('PATCH', r'/api/documents/(\d+)', 'write', (fake, options, m) {
      return fake._editDocument(options, int.parse(m.group(1)!));
    }),
    _Route('DELETE', r'/api/documents/(-?\d+)', 'delete', (fake, options, m) {
      final id = int.parse(m.group(1)!);
      if (id <= 0) {
        return _json(400, {'error': 'Invalid document id'});
      }
      final document = fake._document(id);
      if (document == null) {
        return _json(404, {'error': 'Document not found'});
      }
      final denied = fake._denyUnlessWritable(options, document);
      if (denied != null) return denied;
      fake.documents = [
        for (final d in fake.documents)
          if (d.id != id) d,
      ];
      return ResponseBody.fromString('', 204);
    }),
    _Route('GET', r'/api/users/(\d+)/avatar', 'read', (fake, options, m) {
      final account = fake.keys[_presentedKey(options)];
      if (account == null || !account.hasAvatar) {
        return _json(404, {'error': 'No profile picture'});
      }
      return ResponseBody.fromBytes(
        avatarBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['image/png'],
        },
      );
    }),
    _Route('GET', r'/api/documents/(\d+)/thumb', 'read', (fake, options, m) {
      final id = int.parse(m.group(1)!);
      final document = fake._document(id);
      if (document == null || !document.hasThumbnail) {
        return _json(404, {'error': 'Document not found'});
      }
      return ResponseBody.fromBytes(
        thumbnailBytes(id),
        200,
        headers: {
          Headers.contentTypeHeader: ['image/png'],
          'cache-control': ['private, max-age=3600'],
        },
      );
    }),
    _Route('GET', r'/api/documents/(\d+)/file', 'read', (fake, options, m) {
      final document = fake._document(int.parse(m.group(1)!));
      if (document == null) {
        return _json(404, {'error': 'Document not found'});
      }
      return ResponseBody.fromBytes(
        fileBytes(document),
        200,
        headers: {
          Headers.contentTypeHeader: [document.mimeType],
          'content-disposition': [
            'inline; filename="${document.originalFileName}"',
          ],
          'cache-control': ['private, max-age=300'],
        },
      );
    }),
    _Route('GET', r'/api/calendar', 'read', (fake, options, _) {
      final query = options.uri.queryParameters;
      final from = query['from'];
      final to = query['to'];
      final events =
          fake.calendarEvents
              .where(
                (e) =>
                    (from == null || e.date.compareTo(from) >= 0) &&
                    (to == null || e.date.compareTo(to) <= 0),
              )
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
      return _json(200, {
        'enabled': fake.calendarEnabled,
        'events': [
          for (final e in events)
            {
              'id': e.id,
              'documentId': e.documentId,
              'documentTitle': e.documentTitle,
              'url': 'https://paperless.example/documents/${e.documentId}',
              'title': e.title,
              'date': e.date,
              'time': e.time,
              'kind': e.kind,
              'dismissed': false,
            },
        ],
        'scannedDocuments': 0,
        'scan': {
          'running': false,
          'done': 0,
          'total': 0,
          'found': 0,
          'failed': 0,
          'error': null,
        },
      });
    }),
    _Route('GET', r'/api/metadata', 'read', (fake, options, _) {
      final builtin = fake.archiveMode == FakeArchiveMode.builtin;
      Map<String, Object?> item(FakeMetadataItem i) => {
        'id': i.id,
        'name': i.name,
        'color': ?i.color,
        'document_count': i.documentCount,
        if (builtin && i.libraryId != null) 'library_id': i.libraryId,
      };
      return _json(200, {
        'tags': [for (final i in fake.tags) item(i)],
        'correspondents': [for (final i in fake.correspondents) item(i)],
        'documentTypes': [for (final i in fake.documentTypes) item(i)],
        'customFields': [
          for (final f in fake.customFields)
            {
              'id': f.id,
              'name': f.name,
              'data_type': f.dataType,
              'extra_data': {
                'default_currency': f.defaultCurrency,
                'select_options': f.selectOptions,
              },
              if (builtin && f.libraryId != null) 'library_id': f.libraryId,
            },
        ],
      });
    }),
    _Route('GET', r'/api/(tags|correspondents|document-types)', 'read', (
      fake,
      options,
      m,
    ) {
      return fake._listMetadataKind(m.group(1)!, options.uri.queryParameters);
    }),
    _Route('POST', r'/api/(tags|correspondents|document-types)', 'metadata', (
      fake,
      options,
      m,
    ) {
      return fake._createMetadataKind(m.group(1)!, options);
    }),
    _Route(
      'PATCH',
      r'/api/(tags|correspondents|document-types)/(\d+)',
      'metadata',
      (fake, options, m) {
        return fake._updateMetadataKind(
          m.group(1)!,
          int.parse(m.group(2)!),
          options,
        );
      },
    ),
    _Route(
      'DELETE',
      r'/api/(tags|correspondents|document-types)/(\d+)',
      'metadata',
      (fake, options, m) {
        return fake._deleteMetadataKind(
          m.group(1)!,
          int.parse(m.group(2)!),
          options,
        );
      },
    ),
    _Route('GET', r'/api/libraries', 'read', (fake, options, _) {
      if (fake.archiveMode == FakeArchiveMode.paperless) {
        return _json(409, {
          'error': 'Libraries is not supported by this archive backend',
          'code': 'not_supported_by_backend',
        });
      }
      final allowed = fake.keys[_presentedKey(options)]?.libraryIds;
      return _json(200, [
        for (final library in fake.libraries)
          if (allowed == null || allowed.contains(library.id))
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
    _Route('POST', r'/api/rag/search', 'chat', (fake, options, _) {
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
      final limit = switch (body['limit']) {
        final int n => n.clamp(1, 50),
        _ => 20,
      };
      final ranked = [...fake.semanticSources]
        ..sort((a, b) => b.score.compareTo(a.score));
      return _json(200, {
        'sources': [
          for (final (i, s) in ranked.take(limit).indexed)
            {
              'n': i + 1,
              'documentId': s.documentId,
              'title': s.title,
              'correspondent': s.correspondent,
              'documentType': s.documentType,
              'created': s.created,
              'tags': s.tags,
              'snippet': s.snippet,
              'score': s.score,
              'url': '${FakeInstance.baseUrl}/documents/${s.documentId}',
            },
        ],
        'mode': 'search',
        'tookMs': 7,
      });
    }),
    _Route('GET', r'/api/rag/filters', 'read', (fake, options, _) {
      return _json(200, {
        'correspondents': fake.chatFilterCorrespondents,
        'documentTypes': fake.chatFilterDocumentTypes,
      });
    }),
    _Route('POST', r'/api/rag/chat', 'chat', (fake, options, _) {
      final body = options.data;
      final question = body is Map ? body['question'] : null;
      final history = body is Map ? body['history'] : null;
      if (question is! String || question.isEmpty) {
        return _json(400, {'error': 'Invalid request: body/question Required'});
      }
      if (history is List && history.length > 50) {
        return _json(400, {'error': 'Invalid request: body/history Too big'});
      }
      if (!fake.ragEnabled) {
        return _json(409, {
          'error': 'The document chat (RAG) is disabled in the settings',
        });
      }
      if (!fake.aiConfigured) {
        return _json(409, {
          'error': 'No AI provider is configured',
          'code': 'not_configured',
        });
      }
      return fake._eventStream(
        fake.chatStream?.stream ?? Stream.fromIterable(fake.chatChunks),
      );
    }),
    // Like the Instance: no RAG check and no checks before the stream; a
    // missing Document or AI provider arrives as an error event.
    _Route('POST', r'/api/chat/document/(\d+)', 'chat', (fake, options, m) {
      final body = options.data;
      final message = body is Map ? body['message'] : null;
      final history = body is Map ? body['history'] : null;
      if (message is! String || message.isEmpty) {
        return _json(400, {'error': 'Invalid request: body/message Required'});
      }
      if (history is List && history.length > 50) {
        return _json(400, {'error': 'Invalid request: body/history Too big'});
      }
      if (!fake.aiConfigured) {
        return fake._eventStream(
          Stream.value(FakeSse.error('No AI provider is configured')),
        );
      }
      final id = int.parse(m.group(1)!);
      if (fake._document(id) == null) {
        return fake._eventStream(
          Stream.value(FakeSse.error('Request failed (404): Not found')),
        );
      }
      return fake._eventStream(
        fake.chatStream?.stream ?? Stream.fromIterable(fake.documentChatChunks),
      );
    }),
    _Route('GET', r'/api/api-keys', 'admin', adminOnly: true, (f, o, _) {
      return _json(200, <Object?>[]);
    }),
    _Route('POST', r'/api/documents/upload', 'upload', (fake, options, _) {
      final form = options.data;
      if (form is! FormData || form.files.isEmpty) {
        return _json(400, {'error': 'Send the files as multipart/form-data'});
      }
      return fake._upload(options, form);
    }),
  ];

  /// `POST /api/documents/upload`: one result per file, in order. A
  /// repeated `Idempotency-Key` stores nothing: a file stored before is
  /// answered as `duplicate` of that Document, any other result again.
  Future<ResponseBody> _upload(RequestOptions options, FormData form) async {
    final fields = <String, List<String>>{};
    for (final f in form.fields) {
      (fields[f.key] ??= []).add(f.value);
    }
    final key = options.headers.entries
        .where((e) => e.key.toLowerCase() == 'idempotency-key')
        .map((e) => e.value?.toString())
        .firstOrNull;
    final results = <Map<String, Object?>>[];
    for (final entry in form.files) {
      final file = entry.value;
      final name = file.filename ?? 'upload';
      uploads.add(
        FakeUpload(
          fileName: name,
          contentType: file.contentType?.mimeType,
          length: file.length,
          fields: fields,
          idempotencyKey: key,
        ),
      );
      final replay = key == null ? null : _idempotentResults['$key/$name'];
      final result = switch (replay) {
        {'status': 'stored', 'documentId': final id} => {
          'filename': name,
          'status': 'duplicate',
          'documentId': id,
        },
        null => _store(name, file, fields),
        _ => replay,
      };
      if (key != null && replay == null && result['status'] != 'failed') {
        _idempotentResults['$key/$name'] = result;
      }
      results.add(result);
    }
    if (uploadGate != null) await uploadGate!.future;
    if (loseNextUploadAnswer) {
      loseNextUploadAnswer = false;
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection closed while receiving data',
        error: const SocketException('Connection reset by peer'),
      );
    }
    return _json(200, {'results': results});
  }

  Map<String, Object?> _store(
    String name,
    MultipartFile file,
    Map<String, List<String>> fields,
  ) {
    if (archiveMode == FakeArchiveMode.paperless) {
      return {
        'filename': name,
        'status': 'forwarded',
        'taskId': 'task-${_nextTaskId++}',
      };
    }
    switch (uploadOutcome(name)) {
      case FakeUploadOutcome.stored:
        final id = _nextDocumentId++;
        String? one(String field) => fields[field]?.firstOrNull;
        final libraryId = int.tryParse(one('libraryId') ?? '');
        int? findId(List<FakeMetadataItem> items, String? name) {
          if (name == null || name.isEmpty) return null;
          for (final item in items) {
            if (item.name == name &&
                (libraryId == null ||
                    item.libraryId == null ||
                    item.libraryId == libraryId)) {
              return item.id;
            }
          }
          return null;
        }

        documents = [
          ...documents,
          FakeDocument(
            id,
            title: one('title') ?? name.replaceFirst(RegExp(r'\.[^.]*$'), ''),
            created: one('created'),
            correspondent: findId(correspondents, one('correspondent')),
            documentType: findId(documentTypes, one('documentType')),
            tags: [
              for (final t in fields['tags'] ?? <String>[]) ?findId(tags, t),
            ],
            mimeType: file.contentType?.mimeType ?? 'application/pdf',
            status: uploadedStatus,
            libraryId: libraryId,
            originalFileName: name,
          ),
        ];
        return {'filename': name, 'status': 'stored', 'documentId': id};
      case FakeUploadOutcome.duplicate:
        return {
          'filename': name,
          'status': 'duplicate',
          'documentId': documents.first.id,
        };
      case FakeUploadOutcome.rejected:
        return {
          'filename': name,
          'status': 'rejected',
          'error': 'Unsupported file type',
        };
      case FakeUploadOutcome.failed:
        return {
          'filename': name,
          'status': 'failed',
          'error': 'Could not store the file',
        };
    }
  }

  FakeDocument? _document(int id) {
    for (final document in documents) {
      if (document.id == id) return document;
    }
    return null;
  }

  /// The query parameters that pick and order the Documents. A Built-in
  /// cursor only fits the query it came from.
  static const _listParams = {
    'q', 'query', 'sort', 'tags', 'tagsAll', 'tagsNone', 'correspondent', //
    'documentType', 'library', 'createdFrom', 'createdTo', 'addedFrom',
    'addedTo',
  };

  /// `GET /api/documents` with filters, sort and cursor paging. Built-in
  /// cursors are `fc<offset>~<query>` and are rejected for another query;
  /// Companion cursors are `p<page>` like Paperless-ngx, where an unknown
  /// cursor silently means page 1.
  ResponseBody _listDocuments(Map<String, String> query) {
    final limit = (int.tryParse(query['limit'] ?? '') ?? 25).clamp(1, 250);
    final matching = _filtered(query);
    final companion = archiveMode == FakeArchiveMode.paperless;
    final cursor = query['cursor'];

    final int start;
    if (companion) {
      final page = RegExp(r'^p(\d+)$').firstMatch(cursor ?? '')?.group(1);
      start = ((int.tryParse(page ?? '') ?? 1) - 1) * limit;
    } else {
      final parsed = _parseBuiltinCursor(cursor, query);
      if (parsed == null || parsed > matching.length) {
        return _json(400, {
          'error': 'Invalid cursor',
          'code': 'invalid_cursor',
        });
      }
      start = parsed;
    }
    final end = (start + limit).clamp(0, matching.length);
    final page = start >= matching.length
        ? const <FakeDocument>[]
        : matching.sublist(start, end);
    final String? next;
    if (end >= matching.length) {
      next = null;
    } else if (companion) {
      next = 'p${start ~/ limit + 2}';
    } else {
      next = 'fc$end~${_querySignature(query)}';
    }
    return _json(200, {
      'count': query['count'] == 'false' ? null : matching.length,
      'results': [
        for (final document in page)
          _row(document, searched: (query['q'] ?? query['query'] ?? '') != ''),
      ],
      'nextCursor': next,
    });
  }

  /// `GET /api/documents/facets`: per-id counts over the Documents the
  /// filters match. Ids without Documents are left out, like the server.
  ResponseBody _facets(Map<String, String> query) {
    final matching = _filtered(query);
    List<Map<String, int>> counts(Iterable<int?> ids) {
      final byId = <int, int>{};
      for (final id in ids) {
        if (id != null) byId[id] = (byId[id] ?? 0) + 1;
      }
      return [
        for (final e in byId.entries) {'id': e.key, 'count': e.value},
      ];
    }

    return _json(200, {
      'tags': counts(matching.expand((d) => d.tags)),
      'correspondents': counts(matching.map((d) => d.correspondent)),
      'documentTypes': counts(matching.map((d) => d.documentType)),
      'total': matching.length,
      if (facetsApproximate) 'approximate': true,
    });
  }

  static int? _parseBuiltinCursor(String? cursor, Map<String, String> query) {
    if (cursor == null) return 0;
    final match = RegExp(r'^fc(\d+)(?:~(.*))?$').firstMatch(cursor);
    if (match == null) return null;
    final signature = match.group(2);
    if (signature != null && signature != _querySignature(query)) return null;
    return int.parse(match.group(1)!);
  }

  static String _querySignature(Map<String, String> query) {
    final keys = query.keys.where(_listParams.contains).toList()..sort();
    return base64Url.encode(
      utf8.encode([for (final k in keys) '$k=${query[k]}'].join('&')),
    );
  }

  List<FakeDocument> _filtered(Map<String, String> query) {
    List<int> ids(String key) => [
      for (final part in (query[key] ?? '').split(','))
        ?int.tryParse(part.trim()),
    ];
    final text = (query['q'] ?? query['query'] ?? '').toLowerCase();
    final tagsAny = ids('tags');
    final tagsAll = ids('tagsAll');
    final tagsNone = ids('tagsNone');
    final correspondents = ids('correspondent');
    final types = ids('documentType');
    final libraries = ids('library');
    final indexed = [
      for (final (i, d) in documents.indexed)
        if ((text.isEmpty || d.title.toLowerCase().contains(text)) &&
            (tagsAny.isEmpty || d.tags.any(tagsAny.contains)) &&
            tagsAll.every(d.tags.contains) &&
            !d.tags.any(tagsNone.contains) &&
            (query['correspondent'] != 'none' || d.correspondent == null) &&
            (correspondents.isEmpty ||
                correspondents.contains(d.correspondent)) &&
            (query['documentType'] != 'none' || d.documentType == null) &&
            (types.isEmpty || types.contains(d.documentType)) &&
            (libraries.isEmpty || libraries.contains(_libraryOf(d))) &&
            _inRange(d.created, query['createdFrom'], query['createdTo']) &&
            _inRange(d.added, query['addedFrom'], query['addedTo']))
          (i, d),
    ];
    final sort = query['sort'] ?? (text.isEmpty ? '-created' : 'relevance');
    final descending = sort.startsWith('-');
    final field = descending ? sort.substring(1) : sort;
    int compare((int, FakeDocument) a, (int, FakeDocument) b) {
      final order = switch (field) {
        'created' => (a.$2.created ?? '').compareTo(b.$2.created ?? ''),
        'added' => (a.$2.added ?? '').compareTo(b.$2.added ?? ''),
        'title' => a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase()),
        _ => 0,
      };
      // Ties keep the order of [documents] (a stable sort).
      if (order == 0) return a.$1.compareTo(b.$1);
      return descending ? -order : order;
    }

    indexed.sort(compare);
    return [for (final (_, d) in indexed) d];
  }

  static bool _inRange(String? value, String? from, String? to) {
    if (from == null && to == null) return true;
    if (value == null) return false;
    final day = value.length >= 10 ? value.substring(0, 10) : value;
    if (from != null && day.compareTo(from) < 0) return false;
    if (to != null && day.compareTo(to) > 0) return false;
    return true;
  }

  int? _libraryOf(FakeDocument d) =>
      archiveMode == FakeArchiveMode.builtin ? (d.libraryId ?? 1) : null;

  /// A 403 unless the key may change [document]: with Libraries, it needs
  /// the editor or owner role (or admin) in the Document's Library.
  ResponseBody? _denyUnlessWritable(
    RequestOptions options,
    FakeDocument document,
  ) {
    if (archiveMode != FakeArchiveMode.builtin || !builtinHasLibraries) {
      return null;
    }
    final libraryId = _libraryOf(document);
    final library = libraries.where((l) => l.id == libraryId).firstOrNull;
    final account = keys[_presentedKey(options)];
    final isAdmin = account == null || account.role == 'admin';
    final writable =
        library != null &&
        (library.role == 'editor' ||
            library.role == 'owner' ||
            (library.role == null && isAdmin));
    return writable ? null : _json(403, {'error': 'Forbidden'});
  }

  /// Puts [document] in place of the Document with its id.
  void _replace(FakeDocument document) => documents = [
    for (final d in documents) d.id == document.id ? document : d,
  ];

  /// The id of the [kind] item called [name], created when missing, as the
  /// Instance does for names in an edit.
  int _resolve(String kind, String name) {
    final items = _metadataList(kind);
    final found = items.where((i) => i.name == name).firstOrNull;
    if (found != null) return found.id;
    final id = items.fold(0, (max, i) => i.id > max ? i.id : max) + 1;
    _setMetadataList(kind, [...items, FakeMetadataItem(id, name)]);
    return id;
  }

  /// The new value of a correspondent or document type field of an edit
  /// [body]: kept when absent, cleared by null, else the named item.
  Object? _resolveField(Map<Object?, Object?> body, String field, String kind) {
    if (!body.containsKey(field)) return FakeDocument.keep;
    final name = body[field];
    return name is String && name.trim().isNotEmpty
        ? _resolve(kind, name)
        : null;
  }

  /// `PATCH /api/documents/<id>`: changes the metadata of one Document.
  ResponseBody _editDocument(RequestOptions options, int id) {
    final document = _document(id);
    if (document == null) return _json(404, {'error': 'Document not found'});
    final denied = _denyUnlessWritable(options, document);
    if (denied != null) return denied;
    final body = options.data;
    documentEditRequests.add(body);
    if (body is! Map) return _json(400, {'error': 'Invalid body'});
    final title = body['title'];
    final created = body['created'];
    final tags = body['tags'];
    final libraryId = body['libraryId'];
    final updated = document.edited(
      title: title is String && title.trim().isNotEmpty ? title : null,
      created: created is String ? created : null,
      correspondent: _resolveField(body, 'correspondent', 'correspondents'),
      documentType: _resolveField(body, 'documentType', 'document-types'),
      tags: tags is List
          ? [
              for (final name in tags.whereType<String>())
                _resolve('tags', name),
            ]
          : null,
      libraryId: libraryId is int ? libraryId : null,
    );
    _replace(updated);
    return _json(200, {
      'document': {
        ..._row(updated, searched: false),
        'content': updated.content,
        'has_archive': updated.hasArchive,
      },
      'notes': <String>[],
      'changed': <String>[],
    });
  }

  /// `POST /api/documents/bulk` with `action: edit`.
  ResponseBody _bulkEdit(RequestOptions options, Map<Object?, Object?> body) {
    final edit = body['edit'];
    final rawIds = body['ids'];
    if (edit is! Map || rawIds is! List) {
      return _json(400, {'error': 'Nothing to change'});
    }
    bulkEditRequests.add(edit);
    var ok = 0;
    final failed = <Map<String, Object?>>[];
    for (final id in rawIds.whereType<int>()) {
      final document = _document(id);
      if (document == null) {
        failed.add({'id': id, 'error': 'Document not found'});
        continue;
      }
      if (failEditIds.contains(id) ||
          _denyUnlessWritable(options, document) != null) {
        failed.add({'id': id, 'error': 'Not allowed to change this document'});
        continue;
      }
      final add = edit['addTags'];
      final remove = edit['removeTags'];
      final removed = remove is List
          ? remove.whereType<String>().toSet()
          : const <String>{};
      final added = {
        ...document.tags,
        if (add is List)
          for (final name in add.whereType<String>()) _resolve('tags', name),
      };
      _replace(
        document.edited(
          tags: [
            for (final id in added)
              if (!tags.any((t) => t.id == id && removed.contains(t.name))) id,
          ],
          correspondent: _resolveField(edit, 'correspondent', 'correspondents'),
          documentType: _resolveField(edit, 'documentType', 'document-types'),
        ),
      );
      ok++;
    }
    return _json(200, {'ok': ok, 'failed': failed, 'ref': 'bulk:fake'});
  }

  /// A list row; the snippet comes only with a keyword search.
  Map<String, Object?> _row(FakeDocument d, {required bool searched}) => {
    'id': d.id,
    'title': d.title,
    'created': d.created,
    'correspondent': d.correspondent,
    'document_type': d.documentType,
    'tags': d.tags,
    'added': d.added,
    'modified': d.added,
    'original_file_name': d.originalFileName,
    'mime_type': d.mimeType,
    'page_count': d.pageCount,
    'archive_serial_number': null,
    'storage_path': null,
    'owner': null,
    'library_id': _libraryOf(d),
    'custom_fields': [
      for (final MapEntry(:key, :value) in d.customFields.entries)
        {'field': key, 'value': value},
    ],
    'status': d.status,
    if (searched) 'snippet': ?d.snippet,
  };

  List<FakeMetadataItem> _metadataList(String kind) => switch (kind) {
    'tags' => tags,
    'correspondents' => correspondents,
    'document-types' => documentTypes,
    _ => const [],
  };

  void _setMetadataList(String kind, List<FakeMetadataItem> items) {
    switch (kind) {
      case 'tags':
        tags = items;
      case 'correspondents':
        correspondents = items;
      case 'document-types':
        documentTypes = items;
    }
  }

  /// Null when the caller may manage the Share Links of Document [id]
  /// (Built-in Archive, write access to its Library); else the answer.
  ResponseBody? _shareLinkAccess(RequestOptions options, int id) {
    if (archiveMode != FakeArchiveMode.builtin) {
      return _json(409, {'error': 'Share links need the built-in archive'});
    }
    final document = _document(id);
    if (document == null) return _json(404, {'error': 'Document not found'});
    if (!_canEditMetadataLibrary(options, _libraryOf(document))) {
      return _json(403, {'error': 'Forbidden'});
    }
    return null;
  }

  bool _canEditMetadataLibrary(RequestOptions options, int? libraryId) {
    if (archiveMode != FakeArchiveMode.builtin || !builtinHasLibraries) {
      return true;
    }
    if (libraryId == null) return true;
    final library = libraries.where((l) => l.id == libraryId).firstOrNull;
    if (library == null) return false;
    final account = keys[_presentedKey(options)];
    final isAdmin = account == null || account.role == 'admin';
    return library.role == 'editor' ||
        library.role == 'owner' ||
        (library.role == null && isAdmin);
  }

  Map<String, Object?> _metadataJson(String kind, FakeMetadataItem i) {
    final builtin = archiveMode == FakeArchiveMode.builtin;
    return {
      'id': i.id,
      'name': i.name,
      if (kind == 'tags') 'color': i.color,
      'document_count': i.documentCount,
      if (builtin) 'library_id': i.libraryId,
    };
  }

  ResponseBody _listMetadataKind(String kind, Map<String, String> query) {
    final libFilter = int.tryParse(query['library'] ?? '');
    final items =
        _metadataList(kind)
            .where((i) => libFilter == null || i.libraryId == libFilter)
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return _json(200, [for (final i in items) _metadataJson(kind, i)]);
  }

  ResponseBody _createMetadataKind(String kind, RequestOptions options) {
    final body = options.data;
    if (body is! Map) return _json(400, {'error': 'Invalid request body'});
    final rawName = body['name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      return _json(400, {'error': 'Name is required'});
    }
    final name = rawName.trim();
    final builtin =
        archiveMode == FakeArchiveMode.builtin && builtinHasLibraries;
    final rawLib = body['libraryId'];
    final libraryId = builtin
        ? (rawLib is int
              ? rawLib
              : (libraries.isNotEmpty ? libraries.first.id : null))
        : null;
    if (builtin && !_canEditMetadataLibrary(options, libraryId)) {
      return _json(404, {'error': 'Library not found'});
    }
    final current = _metadataList(kind);
    final duplicate = current.any(
      (i) =>
          i.name.toLowerCase() == name.toLowerCase() &&
          i.libraryId == libraryId,
    );
    if (duplicate) {
      return _json(400, {'error': '"$name" exists already'});
    }
    final rawColor = body['color'];
    final created = FakeMetadataItem(
      _nextMetadataId++,
      name,
      libraryId: libraryId,
      color: kind == 'tags' && rawColor is String ? rawColor : null,
    );
    _setMetadataList(kind, [...current, created]);
    return _json(200, _metadataJson(kind, created));
  }

  ResponseBody _updateMetadataKind(
    String kind,
    int id,
    RequestOptions options,
  ) {
    final body = options.data;
    if (body is! Map) return _json(400, {'error': 'Invalid request body'});
    final current = _metadataList(kind);
    final index = current.indexWhere((i) => i.id == id);
    if (index == -1) return _json(404, {'error': 'Not found'});
    final existing = current[index];
    if (!_canEditMetadataLibrary(options, existing.libraryId)) {
      return _json(404, {'error': 'Not found'});
    }
    final rawName = body['name'];
    final nextName = rawName is String ? rawName.trim() : existing.name;
    if (nextName.isEmpty) {
      return _json(400, {'error': 'Name cannot be empty'});
    }
    final duplicate = current.any(
      (i) =>
          i.id != id &&
          i.name.toLowerCase() == nextName.toLowerCase() &&
          i.libraryId == existing.libraryId,
    );
    if (duplicate) {
      return _json(400, {'error': '"$nextName" exists already'});
    }
    final hasColor = kind == 'tags' && body.containsKey('color');
    final nextColor = hasColor
        ? (body['color'] is String ? body['color'] as String : null)
        : existing.color;
    final updated = FakeMetadataItem(
      existing.id,
      nextName,
      documentCount: existing.documentCount,
      libraryId: existing.libraryId,
      color: nextColor,
    );
    final next = List<FakeMetadataItem>.of(current)..[index] = updated;
    _setMetadataList(kind, next);
    return _json(200, {'ok': true});
  }

  ResponseBody _deleteMetadataKind(
    String kind,
    int id,
    RequestOptions options,
  ) {
    final current = _metadataList(kind);
    final existing = current.where((i) => i.id == id).firstOrNull;
    if (existing == null) return _json(404, {'error': 'Not found'});
    if (!_canEditMetadataLibrary(options, existing.libraryId)) {
      return _json(404, {'error': 'Not found'});
    }
    _setMetadataList(kind, [
      for (final i in current)
        if (i.id != id) i,
    ]);
    return _json(200, {'ok': true});
  }

  ResponseBody _zipStream(Stream<Uint8List> chunks) {
    var ended = false;
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      onListen: () {
        final subscription = chunks.listen(
          out.add,
          onError: (Object error, StackTrace stack) {
            ended = true;
            out.addError(error, stack);
          },
          onDone: () {
            ended = true;
            out.close();
          },
        );
        out.onCancel = () {
          if (!ended) zipDownloadCancellations++;
          return subscription.cancel();
        };
      },
    );
    return ResponseBody(
      out.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/zip'],
        'content-disposition': ['attachment; filename="$zipDownloadFileName"'],
        'cache-control': ['no-store'],
      },
    );
  }

  /// A `text/event-stream` answer carrying [chunks]. Counts it in
  /// [chatCancellations] when the app closes it early.
  ResponseBody _eventStream(Stream<String> chunks) {
    var ended = false;
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      onListen: () {
        final subscription = chunks.listen(
          (chunk) => out.add(Uint8List.fromList(utf8.encode(chunk))),
          // A connection that breaks while streaming.
          onError: out.addError,
          onDone: () {
            ended = true;
            out.close();
          },
        );
        out.onCancel = () {
          if (!ended) chatCancellations++;
          return subscription.cancel();
        };
      },
    );
    return ResponseBody(
      out.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream; charset=utf-8'],
        'cache-control': ['no-cache, no-transform'],
      },
    );
  }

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

/// Builds the server-sent event text a [FakeInstance] chat streams, in the
/// Instance's framing: one `data:` line per event and a blank line.
abstract final class FakeSse {
  static String event(Map<String, Object?> event) =>
      'data: ${jsonEncode(event)}\n\n';

  static String status(String message) =>
      event({'type': 'status', 'message': message});

  static String delta(String text) => event({'type': 'delta', 'text': text});

  static String done() => event({
    'type': 'done',
    'usage': {'promptTokens': 80, 'completionTokens': 8, 'totalTokens': 88},
    'model': 'test-model',
  });

  static String error(String message) =>
      event({'type': 'error', 'message': message});

  /// The keep-alive comment the Instance sends about every 15 seconds.
  static const ping = ': ping\n\n';

  /// A `sources` event; each Source's marker is its position, from 1.
  static String sources(List<FakeSemanticSource> sources) => event({
    'type': 'sources',
    'sources': [
      for (final (i, s) in sources.indexed)
        {
          'n': i + 1,
          'documentId': s.documentId,
          'title': s.title,
          'correspondent': s.correspondent,
          'documentType': s.documentType,
          'created': s.created,
          'tags': s.tags,
          'snippet': s.snippet,
          'score': s.score,
          'page': ?s.page,
          'url': '${FakeInstance.baseUrl}/documents/${s.documentId}',
        },
    ],
  });
}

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

class _PendingTwoFactor {
  _PendingTwoFactor({required this.username, required this.deviceName});

  final String username;
  final String deviceName;
  int failedAttempts = 0;
}
