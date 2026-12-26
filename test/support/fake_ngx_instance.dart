import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'package:paperless_ai/core/instance/paperless_ngx_sso.dart'
    show ssoRedirectUri;

import 'fake_instance.dart'
    show FakeLostAnswer, FakeNetworkFailure, FakeUploadFailure;

export 'fake_instance.dart' show FakeNetworkFailure;

/// Every Django permission on Documents and their metadata that the app
/// reads, as `GET /api/ui_settings/` lists them.
const allNgxDocumentPermissions = {
  'view_document',
  'add_document',
  'change_document',
  'delete_document',
  'view_tag',
  'view_correspondent',
  'view_documenttype',
  'view_storagepath',
  'view_customfield',
  'add_tag',
  'add_correspondent',
  'add_documenttype',
  'change_tag',
  'change_correspondent',
  'change_documenttype',
  'delete_tag',
  'delete_correspondent',
  'delete_documenttype',
  'view_note',
  'add_note',
  'delete_note',
  'view_sharelink',
  'add_sharelink',
  'delete_sharelink',
  'view_paperlesstask',
  'view_savedview',
  'add_savedview',
  'change_savedview',
  'delete_savedview',
};

/// One Saved View of a [FakeNgxInstance]: [rules] are its `filter_rules`
/// as `(rule_type, value)` pairs.
class FakeNgxSavedView {
  const FakeNgxSavedView({
    required this.id,
    required this.name,
    this.rules = const [],
    this.sortField = 'created',
    this.sortReverse = true,
    this.showInSidebar = false,
    this.userCanChange = true,
  });

  final int id;
  final String name;
  final List<(int, String?)> rules;
  final String? sortField;
  final bool sortReverse;

  /// `show_in_sidebar`, which the view carries up to API v9; from v10 on
  /// it lives in the UI settings (`saved_views.sidebar_views_visible_ids`).
  final bool showInSidebar;

  /// `user_can_change`: false for a view another user shared without
  /// the change permission.
  final bool userCanChange;

  FakeNgxSavedView copyWith({String? name}) => FakeNgxSavedView(
    id: id,
    name: name ?? this.name,
    rules: rules,
    sortField: sortField,
    sortReverse: sortReverse,
    showInSidebar: showInSidebar,
    userCanChange: userCanChange,
  );
}

/// One Share Link of a [FakeNgxInstance].
class FakeNgxShareLink {
  const FakeNgxShareLink({
    required this.id,
    required this.document,
    required this.slug,
    this.created = '2026-11-01T10:00:00Z',
    this.expiration,
    this.fileVersion = 'archive',
  });

  final int id;
  final int document;
  final String slug;
  final String created;
  final String? expiration;
  final String fileVersion;
}

/// One note on a [FakeNgxDocument].
class FakeNgxNote {
  const FakeNgxNote({
    required this.id,
    required this.note,
    this.created = '2026-01-20T10:15:00.123456+01:00',
    this.userId = 3,
    this.username = 'casey',
    this.firstName = '',
    this.lastName = '',
  });

  final int id;
  final String note;
  final String created;
  final int userId;
  final String username;
  final String firstName;
  final String lastName;

  Map<String, Object?> toJson() => {
    'id': id,
    'note': note,
    'created': created,
    'user': {
      'id': userId,
      'username': username,
      'first_name': firstName,
      'last_name': lastName,
    },
  };
}

/// One user of a [FakeNgxInstance]: credentials, API Token, Django
/// permissions and, when [mfaCode] is set, TOTP two-factor sign-in.
class FakeNgxUser {
  const FakeNgxUser({
    required this.id,
    required this.username,
    required this.password,
    required this.token,
    this.permissions = allNgxDocumentPermissions,
    this.isSuperuser = false,
    this.mfaCode,
    this.firstName = '',
    this.lastName = '',
  });

  final int id;
  final String username;
  final String password;

  /// The user's one API Token, as `POST /api/token/` hands it out.
  final String token;

  /// Global Django permission codenames such as `view_document`. A
  /// superuser has every permission whatever this says.
  final Set<String> permissions;
  final bool isSuperuser;

  /// The TOTP code the user must send with the password; null without MFA.
  final String? mfaCode;
  final String firstName;
  final String lastName;

  bool may(String permission) =>
      isSuperuser || permissions.contains(permission);
}

/// An OpenID Connect app of a [FakeNgxInstance]'s django-allauth setup,
/// offered to apps through its headless API.
class FakeNgxSsoProvider {
  const FakeNgxSsoProvider({
    this.id = 'keycloak',
    this.name = 'Keycloak',
    this.clientId = 'paperless',
    this.openIdConfigurationUrl,
  });

  final String id;
  final String name;
  final String clientId;

  /// The discovery URL the Instance lists; null for the fake provider's.
  final String? openIdConfigurationUrl;
}

/// One Document of a [FakeNgxInstance], with Paperless-ngx field names.
class FakeNgxDocument {
  FakeNgxDocument({
    required this.id,
    required this.title,
    this.created = '2026-01-15',
    this.added = '2026-01-16T09:30:00+01:00',
    this.correspondent,
    this.documentType,
    this.storagePath,
    this.tags = const [],
    this.mimeType = 'application/pdf',
    this.originalFileName,
    this.pageCount = 1,
    this.content = '',
    this.customFields = const [],
    this.hasArchive = true,
    this.owner = 1,
    this.userCanChange = true,
    this.userCanDelete = true,
    this.userCanView = true,
    this.notes = const [],
    this.deletedAt,
    this.checksum,
    String? archiveChecksum,
  }) : archiveChecksum = archiveChecksum ?? 'archive-$id';

  final int id;
  String title;

  /// The checksum of its original file, in lower-case hex: SHA-256 on
  /// 3.x, MD5 on 2.x. `checksum__iexact` filters by it.
  String? checksum;

  /// `created`: a plain date in API v9 (`YYYY-MM-DD`).
  String created;

  /// `added`: an ISO date-time.
  String added;
  int? correspondent;
  int? documentType;
  int? storagePath;
  List<int> tags;
  String mimeType;
  String? originalFileName;
  int pageCount;
  String content;

  /// `custom_fields`: `{field, value}` pairs.
  List<Map<String, Object?>> customFields;

  /// Whether Paperless-ngx made an archived PDF; without one,
  /// `/download/` serves the original file (an image, an Office file).
  bool hasArchive;

  /// The user id owning the Document; null for none.
  int? owner;

  /// Object permissions of the requesting user: `user_can_change`, and
  /// whether a `DELETE` is allowed (Paperless-ngx tells that only by
  /// trying).
  bool userCanChange;
  bool userCanDelete;

  /// Whether the user may view it; only `bulk_download` checks it, as the
  /// list would not show it otherwise.
  bool userCanView;

  /// Its notes, newest first.
  List<FakeNgxNote> notes;

  /// `deleted_at`, once in the trash.
  String? deletedAt;

  /// `archive_checksum` of its metadata while it [hasArchive]: changes
  /// once Paperless-ngx made the archived PDF again.
  String archiveChecksum;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'created': created,
    'created_date': created,
    'added': added,
    'modified': added,
    'correspondent': correspondent,
    'document_type': documentType,
    'storage_path': storagePath,
    'tags': tags,
    'content': content,
    'archive_serial_number': null,
    'original_file_name': originalFileName ?? '$title.pdf',
    'archived_file_name': hasArchive ? '$title.pdf' : null,
    'mime_type': mimeType,
    'page_count': pageCount,
    'owner': owner,
    'user_can_change': userCanChange,
    'is_shared_by_requester': false,
    'notes': [for (final n in notes) n.toJson()],
    'custom_fields': customFields,
    'deleted_at': ?deletedAt,
  };
}

/// A tag, correspondent, document type or Custom Field of a
/// [FakeNgxInstance].
class FakeNgxItem {
  const FakeNgxItem({
    required this.id,
    required this.name,
    this.color,
    this.dataType,
    this.extraData,
    this.userCanChange = true,
    this.parent,
  });

  final int id;
  final String name;

  /// The requesting user's object permission (`user_can_change`).
  final bool userCanChange;

  /// Tags only: the parent tag's id (Paperless-ngx 3.x hierarchy).
  final int? parent;

  FakeNgxItem renamed(String name, {String? color}) => FakeNgxItem(
    id: id,
    name: name,
    color: color ?? this.color,
    dataType: dataType,
    extraData: extraData,
    userCanChange: userCanChange,
    parent: parent,
  );

  /// Tags only, as `#rrggbb`.
  final String? color;

  /// Custom Fields only, such as `string` or `monetary`.
  final String? dataType;

  /// Custom Fields only: `extra_data`, such as `select_options` or
  /// `default_currency`; no options when null.
  final Map<String, Object?>? extraData;
}

/// One file `POST /api/documents/post_document/` received.
class FakeNgxUpload {
  const FakeNgxUpload({
    required this.fileName,
    required this.contentType,
    required this.length,
    required this.fields,
    required this.taskId,
    required this.bytes,
  });

  final String fileName;
  final String? contentType;
  final int length;

  /// The file's content.
  final Uint8List bytes;

  /// The form fields besides the file.
  final Map<String, List<String>> fields;

  /// The task UUID the Instance answered with.
  final String taskId;
}

/// An in-memory Paperless-ngx Instance behind dio's [HttpClientAdapter]
/// seam, separate from the Paperless-AI `FakeInstance`. It reproduces the
/// parts of the Paperless-ngx HTTP contract the app uses (Django REST
/// framework): token auth, `Accept` version negotiation, trailing-slash
/// redirects, page-numbered lists, DRF error bodies and the unauthenticated
/// answers the app detects a Paperless-ngx Instance by.
///
/// Configure it through the public fields; inspect [requests] to check what
/// the app sent.
class FakeNgxInstance implements HttpClientAdapter {
  FakeNgxInstance({
    this.version = '2.20.0',
    Set<int>? apiVersions,
    List<FakeNgxUser>? users,
  }) : apiVersions = apiVersions ?? {for (var v = 1; v <= 9; v++) v},
       users = users ?? [defaultUser];

  /// Base URL to connect to.
  static const baseUrl = 'https://fake.ngx';

  static const validUsername = 'casey';
  static const validPassword = 'correct-horse-battery-staple';

  /// The API Token of [defaultUser]: 40 hex digits, like a real one.
  static const validToken = '0123456789abcdef0123456789abcdef01234567';

  /// A user with every Document permission and no MFA.
  static const defaultUser = FakeNgxUser(
    id: 3,
    username: validUsername,
    password: validPassword,
    token: validToken,
    firstName: 'Casey',
    lastName: 'Jones',
  );

  /// The Paperless-ngx release, sent as `X-Version`.
  String version;

  /// The API versions the Instance accepts in `Accept: …; version=N`:
  /// 1–9 on 2.16–2.20, 9–10 on 3.x. The newest is sent as `X-Api-Version`.
  Set<int> apiVersions;

  final List<FakeNgxUser> users;

  List<FakeNgxDocument> documents = [];
  List<FakeNgxItem> tags = [];
  List<FakeNgxItem> correspondents = [];
  List<FakeNgxItem> documentTypes = [];
  List<FakeNgxItem> storagePaths = [];
  List<FakeNgxItem> customFields = [];

  /// The Saved Views `GET /api/saved_views/` lists.
  List<FakeNgxSavedView> savedViews = [];

  /// Custom Field ids whose values a Document `PATCH` refuses whatever
  /// they are, as a server-side rule the app cannot check beforehand.
  Set<int> rejectCustomFieldIds = {};

  /// The file types `post_document` accepts; anything else is refused
  /// with 400, as Paperless-ngx refuses a type it cannot consume. Without
  /// Tika, as here, that includes Office files; add them to switch it on.
  final Set<String> supportedUploadTypes = {
    'application/pdf',
    'image/png',
    'image/jpeg',
    'image/tiff',
    'image/webp',
    'image/gif',
    'text/plain',
  };

  /// The `settings` of `GET /api/ui_settings/`.
  Map<String, Object?> uiSettings = {'trash_delay': 30};

  /// The API version of the request being answered.
  int _servedApiVersion = 9;

  /// The API version each request was answered in, in order.
  final List<int> servedApiVersions = [];

  /// Simulates a network failure for every request.
  FakeNetworkFailure? networkFailure;

  /// When set, every request answers with this HTTP 5xx status (an HTML
  /// page, like a reverse proxy).
  int? serverErrorStatus;

  /// When true a reverse-proxy login (Authelia, Authentik, …) sits in front
  /// and redirects every request to its own login page.
  bool behindProxyLogin = false;

  /// Lets a test fail single requests: return an HTTP status to answer
  /// [request] with (a DRF error body), or null to answer it normally. Runs
  /// after auth and permission checks.
  int? Function(RequestOptions request)? failRequest;

  /// Lets a test hold back the answer to [request] until the returned
  /// future completes; null answers at once.
  Future<void>? Function(RequestOptions request)? holdAnswer;

  /// Lets a test lose the answer to [request], which the Instance handled:
  /// return how, or null to deliver it.
  FakeLostAnswer? Function(RequestOptions request)? loseAnswer;

  /// Every request the app sent, in order, those to the identity
  /// provider at [idpBaseUrl] included.
  final List<RequestOptions> requests = [];

  // --- single sign-on --------------------------------------------------

  /// The identity provider the [ssoProviders] sign in at; requests to its
  /// host are answered by this fake too.
  static const idpBaseUrl = 'https://idp.fake.ngx';

  /// The single sign-on providers the headless API (3.x only) offers apps.
  List<FakeNgxSsoProvider> ssoProviders = [];

  /// The user the identity provider signs in.
  FakeNgxUser? ssoUser = defaultUser;

  /// False: no Paperless-ngx user is linked to the provider's account and
  /// sign-up is closed, so the Instance asks for a sign-up.
  bool ssoUserLinked = true;

  /// When set, the provider's token endpoint refuses with this OAuth error,
  /// such as `invalid_client` for a confidential client.
  String? idpTokenError;

  /// The scope the Instance asks its provider for.
  String ssoScope = 'openid profile email groups';

  /// The CSRF cookie the browser endpoints set.
  static const csrfToken = 'fake-csrf-token';

  final Map<String, ({String clientId, String challenge})> _codes = {};
  final Map<String, ({String clientId, FakeNgxUser user})> _idTokens = {};
  final Map<String, FakeNgxUser> _pendingSessions = {};
  int _nextSso = 1;

  /// Ends every sign-in that waits for its two-factor code.
  void expireSsoSessions() => _pendingSessions.clear();

  /// Signs [ssoUser] in at the identity provider for the authorization
  /// request [url], as the browser would, and returns the code the
  /// provider sends back. Throws [StateError] for a request the provider
  /// would refuse.
  String authorize(Uri url) {
    final q = url.queryParameters;
    if ('${url.scheme}://${url.host}${url.path}' != '$idpBaseUrl/authorize' ||
        q['redirect_uri'] != ssoRedirectUri ||
        q['response_type'] != 'code' ||
        q['code_challenge_method'] != 'S256' ||
        (q['code_challenge'] ?? '').isEmpty ||
        (q['state'] ?? '').isEmpty ||
        !ssoProviders.any((p) => p.clientId == q['client_id'])) {
      throw StateError('authorization request refused: $url');
    }
    final code = 'code-${_nextSso++}';
    _codes[code] = (clientId: q['client_id']!, challenge: q['code_challenge']!);
    return code;
  }

  /// Every upload the Instance received, in order.
  final List<FakeNgxUpload> uploads = [];

  /// The Documents deleted, in Paperless-ngx's trash, newest deletion
  /// last. `GET /api/trash/` lists those the user owns or nobody owns.
  List<FakeNgxDocument> trashed = [];

  /// The `deleted_at` a Document gets when it is deleted.
  String deletionTime = '2026-12-01T10:00:00Z';

  /// The bodies of each `POST` creating a tag, correspondent or document
  /// type, by list path such as `/api/tags/`.
  final Map<String, List<Map<String, Object?>>> created = {};

  int _nextTask = 1;
  int _nextDocumentId = 500;

  /// `PAPERLESS_CONSUMER_DELETE_DUPLICATES`: 3.x refuses a duplicate only
  /// with it, and consumes one into a second Document by default. 2.x
  /// always refuses a duplicate.
  bool consumerDeleteDuplicates = false;

  /// Whether consuming refuses a file whose checksum a Document has.
  bool get refusesDuplicates => _major < 3 || consumerDeleteDuplicates;

  int get _major => int.tryParse(version.split('.').first) ?? 2;

  /// The checksum Paperless-ngx keeps of [bytes]: SHA-256 on 3.x, MD5 on
  /// 2.x.
  String checksumOf(List<int> bytes) =>
      '${(_major >= 3 ? sha256 : md5).convert(bytes)}';

  /// When true, the next `post_document` takes the file but its answer is
  /// lost on the way back, like a connection that drops. Resets itself.
  bool loseNextUploadAnswer = false;

  /// When set, the next `post_document` takes the file but is answered with
  /// this status, like a reverse proxy that gave up waiting. Resets itself.
  int? nextUploadGatewayError;

  /// The body of the multipart request being answered.
  Uint8List? _multipartBody;

  /// The thumbnail `/thumb/` answers: a WebP header followed by the id, so
  /// every Document's bytes differ.
  static Uint8List thumbnailBytes(int id) => Uint8List.fromList([
    ...ascii.encode('RIFF'),
    0,
    0,
    0,
    0,
    ...ascii.encode('WEBPVP8 '),
    ...utf8.encode('$id'),
  ]);

  /// The archived PDF per Document id that `/download/` answers instead of
  /// [fileBytes].
  final Map<int, Uint8List> files = {};

  /// The thumbnail per Document id that `/thumb/` answers instead of
  /// [thumbnailBytes].
  final Map<int, Uint8List> thumbnails = {};

  /// The file `/download/` answers: a tiny PDF.
  static Uint8List fileBytes(int id) =>
      Uint8List.fromList(utf8.encode('%PDF-1.4\n% Document $id\n%%EOF\n'));

  /// The original file of a Document without an archived PDF: a PNG for
  /// an image, otherwise [fileBytes].
  static Uint8List originalBytes(FakeNgxDocument document) =>
      document.mimeType == 'image/png'
      ? Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          ...utf8.encode('${document.id}'),
        ])
      : fileBytes(document.id);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.data is FormData) {
      final body = BytesBuilder(copy: false);
      await requestStream?.forEach(body.add);
      _multipartBody = body.takeBytes();
    }
    switch (networkFailure) {
      case FakeNetworkFailure.unreachable:
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Failed host lookup',
          error: const SocketException('Failed host lookup: fake.ngx'),
        );
      case FakeNetworkFailure.certificate:
        throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
      case FakeNetworkFailure.timeout:
        throw DioException.connectionTimeout(
          requestOptions: options,
          timeout: options.connectTimeout ?? Duration.zero,
        );
      case null:
        break;
    }
    if (options.uri.host == Uri.parse(idpBaseUrl).host) return _idp(options);
    if (serverErrorStatus case final status?) {
      return _html(status, '<h1>Bad Gateway</h1>');
    }
    if (behindProxyLogin) {
      return _redirect(302, 'https://auth.example/login?rd=$baseUrl');
    }

    final path = options.uri.path;
    final method = options.method.toUpperCase();

    if (path.startsWith('/api/auth/headless/') && _major >= 3) {
      return _headless(options, path, method);
    }

    // Django's APPEND_SLASH: a known route without its slash redirects;
    // anything else outside the API ends at the login page.
    if (!path.endsWith('/')) {
      if (_routeFor(method, '$path/') != null || path == '/api/token') {
        return _redirect(301, '$path/');
      }
      return _redirect(302, '/accounts/login/?next=$path');
    }
    if (path == '/api/') return _redirect(302, 'schema/view/');

    // DRF determines the version before anything else, even before the
    // method is checked.
    final requested = _requestedApiVersion(options);
    if (requested != null && !apiVersions.contains(requested)) {
      return _json(406, {'detail': 'Invalid version in "Accept" header.'});
    }
    // Without a version DRF answers in the newest one.
    _servedApiVersion = requested ?? apiVersions.reduce(_max);
    servedApiVersions.add(_servedApiVersion);

    if (path == '/api/token/') return _token(options, method);

    final user = _authenticatedUser(options);
    if (user == null) {
      final presented = _presentedToken(options) != null;
      return _json(
        401,
        {
          'detail': presented
              ? 'Invalid token.'
              : 'Authentication credentials were not provided.',
        },
        headers: {
          'www-authenticate': ['Token'],
        },
      );
    }

    final route = _routeFor(method, path);
    if (route == null) {
      return path.startsWith('/api/')
          ? _json(404, {'detail': 'Not found.'})
          : _redirect(302, '/accounts/login/?next=$path');
    }
    final (handler, match) = route;
    if (handler.permission case final permission? when !user.may(permission)) {
      return _json(403, {
        'detail': 'You do not have permission to perform this action.',
      });
    }
    if (failRequest?.call(options) case final status?) {
      return _json(status, {'detail': 'Simulated failure'});
    }
    final answer = await handler.handle(this, options, match, user);
    await holdAnswer?.call(options);
    loseAnswer?.call(options)?.lose(options);
    return _withVersionHeaders(answer);
  }

  @override
  void close({bool force = false}) {}

  // --- auth ---------------------------------------------------------------

  /// `/api/token/`: `POST` exchanges username and password (and the MFA
  /// code) for the user's API Token; other methods are not allowed, which
  /// is how the app recognises a Paperless-ngx Instance without signing in.
  ResponseBody _token(RequestOptions options, String method) {
    if (method != 'POST') {
      return _json(
        405,
        {'detail': 'Method "$method" not allowed.'},
        headers: {
          'allow': ['POST, OPTIONS'],
        },
      );
    }
    final body = _jsonBody(options);
    final username = body['username'];
    final password = body['password'];
    if (username is! String || password is! String) {
      return _json(400, {
        if (username is! String) 'username': ['This field is required.'],
        if (password is! String) 'password': ['This field is required.'],
      });
    }
    final user = users
        .where((u) => u.username == username && u.password == password)
        .firstOrNull;
    if (user == null) {
      return _json(400, {
        'non_field_errors': ['Unable to log in with provided credentials.'],
      });
    }
    if (user.mfaCode case final expected?) {
      final code = body['code'];
      if (code is! String || code.isEmpty) {
        return _json(400, {
          'non_field_errors': ['MFA code is required'],
        });
      }
      if (code != expected) {
        return _json(400, {
          'non_field_errors': ['Invalid MFA code'],
        });
      }
    }
    return _json(200, {'token': user.token});
  }

  /// The identity provider: discovery document and token endpoint.
  ResponseBody _idp(RequestOptions options) {
    final path = options.uri.path;
    if (options.method == 'GET' &&
        path == '/.well-known/openid-configuration') {
      return _json(200, {
        'issuer': idpBaseUrl,
        'authorization_endpoint': '$idpBaseUrl/authorize',
        'token_endpoint': '$idpBaseUrl/token',
      });
    }
    if (options.method == 'POST' && path == '/token') {
      if (idpTokenError case final error?) {
        return _json(400, {
          'error': error,
          'error_description': 'Refused by the fake provider',
        });
      }
      final form = _jsonBody(options);
      final issued = _codes.remove(form['code']);
      final verifier = form['code_verifier'];
      final challenge = verifier is String
          ? base64Url
                .encode(sha256.convert(ascii.encode(verifier)).bytes)
                .replaceAll('=', '')
          : null;
      if (issued == null ||
          form['grant_type'] != 'authorization_code' ||
          form['client_id'] != issued.clientId ||
          form['redirect_uri'] !=
              'io.github.xxroxxerxx.paperlessai:/oauth/callback' ||
          challenge != issued.challenge ||
          ssoUser == null) {
        return _json(400, {'error': 'invalid_grant'});
      }
      final idToken = 'id-token-${_nextSso++}';
      _idTokens[idToken] = (clientId: issued.clientId, user: ssoUser!);
      return _json(200, {
        'access_token': 'idp-access-token',
        'id_token': idToken,
        'token_type': 'Bearer',
      });
    }
    return _json(404, {'error': 'not_found'});
  }

  /// django-allauth's headless API under `/api/auth/headless/`.
  ResponseBody _headless(RequestOptions options, String path, String method) {
    const app = '/api/auth/headless/app/v1';
    const browser = '/api/auth/headless/browser/v1';
    final providers = [
      for (final p in ssoProviders)
        {
          'id': p.id,
          'name': p.name,
          'flows': ['provider_redirect', 'provider_token'],
          'client_id': p.clientId,
          'openid_configuration_url':
              p.openIdConfigurationUrl ??
              '$idpBaseUrl/.well-known/openid-configuration',
        },
    ];
    switch ((method, path)) {
      case ('GET', '$app/config'):
        return _json(200, {
          'status': 200,
          'data': {
            'socialaccount': {'providers': providers},
          },
        });
      case ('GET', '$browser/config'):
        return _json(
          200,
          {
            'status': 200,
            'data': {
              'socialaccount': {'providers': providers},
            },
          },
          headers: {
            'set-cookie': ['csrftoken=$csrfToken; Path=/; SameSite=Lax'],
          },
        );
      case ('POST', '$browser/auth/provider/redirect'):
        final cookie = _header(options, 'cookie') ?? '';
        final form = _jsonBody(options);
        if (!cookie.contains('csrftoken=$csrfToken') ||
            _header(options, 'x-csrftoken') != csrfToken ||
            _header(options, 'referer') == null) {
          return _html(403, '<h1>CSRF verification failed.</h1>');
        }
        final provider = ssoProviders
            .where((p) => p.id == form['provider'])
            .firstOrNull;
        if (provider == null) return _html(400, '<h1>Bad provider</h1>');
        return _redirect(
          302,
          Uri.parse('$idpBaseUrl/authorize')
              .replace(
                queryParameters: {
                  'client_id': provider.clientId,
                  'scope': ssoScope,
                  'response_type': 'code',
                },
              )
              .toString(),
        );
      case ('POST', '$app/auth/provider/token'):
        final body = _jsonBody(options);
        final token = body['token'];
        final issued = token is Map ? _idTokens[token['id_token']] : null;
        final provider = ssoProviders
            .where((p) => p.id == body['provider'])
            .firstOrNull;
        if (issued == null ||
            provider == null ||
            token is! Map ||
            token['client_id'] != provider.clientId ||
            issued.clientId != provider.clientId) {
          return _json(400, {
            'status': 400,
            'errors': [
              {'message': 'Invalid token.', 'code': 'invalid_token'},
            ],
          });
        }
        if (!ssoUserLinked) {
          return _json(401, {
            'status': 401,
            'data': {
              'flows': [
                {'id': 'provider_signup', 'is_pending': true},
              ],
            },
            'meta': {'is_authenticated': false, 'session_token': 'signup'},
          });
        }
        final user = issued.user;
        if (user.mfaCode != null) {
          final session = 'session-${_nextSso++}';
          _pendingSessions[session] = user;
          return _json(401, {
            'status': 401,
            'data': {
              'flows': [
                {'id': 'provider_token'},
                {
                  'id': 'mfa_authenticate',
                  'is_pending': true,
                  'types': ['totp'],
                },
              ],
            },
            'meta': {'is_authenticated': false, 'session_token': session},
          });
        }
        return _signedIn(user);
      case ('POST', '$app/auth/2fa/authenticate'):
        final user = _pendingSessions[_header(options, 'x-session-token')];
        if (user == null) {
          return _json(410, {
            'status': 410,
            'meta': {'is_authenticated': false},
          });
        }
        if (_jsonBody(options)['code'] != user.mfaCode) {
          return _json(400, {
            'status': 400,
            'errors': [
              {'message': 'Incorrect code.', 'code': 'incorrect_code'},
            ],
          });
        }
        _pendingSessions.remove(_header(options, 'x-session-token'));
        return _signedIn(user);
    }
    return _json(404, {'status': 404});
  }

  static ResponseBody _signedIn(FakeNgxUser user) => _json(200, {
    'status': 200,
    'data': {
      'user': {'id': user.id, 'username': user.username},
    },
    'meta': {
      'is_authenticated': true,
      'session_token': 'signed-in',
      'access_token': user.token,
    },
  });

  FakeNgxUser? _authenticatedUser(RequestOptions options) {
    final token = _presentedToken(options);
    if (token == null) return null;
    return users.where((u) => u.token == token).firstOrNull;
  }

  static String? _presentedToken(RequestOptions options) {
    final header = _header(options, 'authorization');
    return RegExp(r'^Token (\S+)$').firstMatch(header ?? '')?.group(1);
  }

  static int? _requestedApiVersion(RequestOptions options) {
    final accept = _header(options, 'accept') ?? '';
    final match = RegExp(r'version\s*=\s*(\d+)').firstMatch(accept);
    return match == null ? null : int.parse(match.group(1)!);
  }

  static String? _header(RequestOptions options, String name) {
    for (final MapEntry(:key, :value) in options.headers.entries) {
      if (key.toLowerCase() == name) return value?.toString();
    }
    return null;
  }

  ResponseBody _withVersionHeaders(ResponseBody answer) {
    answer.headers['x-api-version'] = ['${apiVersions.reduce(_max)}'];
    answer.headers['x-version'] = [version];
    return answer;
  }

  static int _max(int a, int b) => a > b ? a : b;

  // --- routes -------------------------------------------------------------

  static final List<_NgxRoute> _routes = [
    _NgxRoute('GET', r'/api/ui_settings/', null, (f, o, m, u) => f._ui(u)),
    _NgxRoute(
      'GET',
      r'/api/saved_views/',
      'view_savedview',
      (f, o, m, u) => f._page(o, [
        for (final view in f.savedViews) f._savedViewJson(view, u),
      ]),
    ),
    _NgxRoute(
      'POST',
      r'/api/saved_views/',
      'add_savedview',
      (f, o, m, u) => f._createSavedView(o, u),
    ),
    _NgxRoute(
      'PATCH',
      r'/api/saved_views/(\d+)/',
      'change_savedview',
      (f, o, m, u) => f._savedView(m, (view) {
        final name = _jsonBody(o)['name'];
        if (name is! String || name.trim().isEmpty) {
          return _json(400, {
            'name': ['This field may not be blank.'],
          });
        }
        final renamed = view.copyWith(name: name);
        f.savedViews = [
          for (final v in f.savedViews) v.id == view.id ? renamed : v,
        ];
        return _json(200, f._savedViewJson(renamed, u));
      }),
    ),
    _NgxRoute(
      'DELETE',
      r'/api/saved_views/(\d+)/',
      'delete_savedview',
      (f, o, m, u) => f._savedView(m, (view) {
        f.savedViews = [
          for (final v in f.savedViews)
            if (v.id != view.id) v,
        ];
        return ResponseBody.fromString('', 204);
      }),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/',
      'view_document',
      (f, o, m, u) => f._documentList(o),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/',
      'view_document',
      (f, o, m, u) => f._document(m, (d) => _json(200, d.toJson())),
    ),
    _NgxRoute(
      'PATCH',
      r'/api/documents/(\d+)/',
      'change_document',
      (f, o, m, u) => f._document(m, (d) => f._patchDocument(o, d)),
    ),
    _NgxRoute(
      'DELETE',
      r'/api/documents/(\d+)/',
      'delete_document',
      (f, o, m, u) => f._document(m, f._deleteDocument),
    ),
    for (final (path, model) in const [
      ('/api/tags/', 'tag'),
      ('/api/correspondents/', 'correspondent'),
      ('/api/document_types/', 'documenttype'),
    ]) ...[
      _NgxRoute(
        'POST',
        path,
        'add_$model',
        (f, o, m, u) => f._createItem(path, o),
      ),
      _NgxRoute(
        'PATCH',
        '$path'
            r'(\d+)/',
        'change_$model',
        (f, o, m, u) => f._patchItem(path, int.parse(m.group(1)!), o),
      ),
      _NgxRoute(
        'DELETE',
        '$path'
            r'(\d+)/',
        'delete_$model',
        (f, o, m, u) => f._deleteItem(path, int.parse(m.group(1)!)),
      ),
    ],
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/thumb/',
      'view_document',
      (f, o, m, u) => f._document(
        m,
        (d) => _bytes(f.thumbnails[d.id] ?? thumbnailBytes(d.id), 'image/webp'),
      ),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/download/',
      'view_document',
      (f, o, m, u) => f._document(
        m,
        (d) => d.hasArchive && o.uri.queryParameters['original'] != 'true'
            ? _bytes(f.files[d.id] ?? fileBytes(d.id), 'application/pdf')
            : _bytes(originalBytes(d), d.mimeType),
      ),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/selection_data/',
      'view_document',
      (f, o, m, u) => f._selectionData(o),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/bulk_edit/',
      'change_document',
      (f, o, m, u) => f._bulkEdit(o, u),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/merge/',
      'change_document',
      (f, o, m, u) => f._mergeEndpoint(o, u),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/(\d+)/update_version/',
      'change_document',
      (f, o, m, u) => f._document(m, (d) => f._updateVersion(o, d)),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/edit_pdf/',
      'change_document',
      (f, o, m, u) => f._editPdfEndpoint(o, u),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/metadata/',
      'view_document',
      (f, o, m, u) => f._document(
        m,
        (d) => _json(200, {
          if (!f.withoutChecksums) ...{
            'original_checksum': d.checksum ?? 'original-${d.id}',
            'archive_checksum': d.hasArchive ? d.archiveChecksum : null,
          },
          'original_mime_type': d.mimeType,
          'has_archive_version': d.hasArchive,
        }),
      ),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/notes/',
      'view_note',
      (f, o, m, u) => f._document(m, f._notes),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/(\d+)/notes/',
      'add_note',
      (f, o, m, u) => f._document(m, (d) => f._addNote(o, d, u)),
    ),
    _NgxRoute(
      'DELETE',
      r'/api/documents/(\d+)/notes/',
      'delete_note',
      (f, o, m, u) => f._document(m, (d) => f._deleteNote(o, d)),
    ),
    _NgxRoute(
      'GET',
      r'/api/tasks/',
      'view_paperlesstask',
      (f, o, m, u) => f._tasks(o),
    ),
    _NgxRoute(
      'GET',
      r'/api/share_links/',
      'view_sharelink',
      (f, o, m, u) => f._page(o, [
        for (final l in f.shareLinks) f._shareLinkJson(l, withDocument: true),
      ]),
    ),
    _NgxRoute(
      'POST',
      r'/api/share_links/',
      'add_sharelink',
      (f, o, m, u) => f._createShareLink(o),
    ),
    _NgxRoute(
      'DELETE',
      r'/api/share_links/(\d+)/',
      'delete_sharelink',
      (f, o, m, u) => f._deleteShareLink(int.parse(m.group(1)!)),
    ),
    _NgxRoute(
      'GET',
      r'/api/documents/(\d+)/share_links/',
      'change_document',
      (f, o, m, u) => f._document(m, f._documentShareLinks),
    ),
    _NgxRoute(
      'GET',
      r'/api/trash/',
      'delete_document',
      (f, o, m, u) => f._page(o, [
        for (final d in f.trashed.reversed)
          if (d.owner == null || d.owner == u.id) d.toJson(),
      ]),
    ),
    _NgxRoute(
      'POST',
      r'/api/trash/',
      'delete_document',
      (f, o, m, u) => f._trashAction(o, u),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/chat/',
      'view_document',
      (f, o, m, u) => f._chat(o),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/bulk_download/',
      'view_document',
      (f, o, m, u) => f._bulkDownload(o),
    ),
    _NgxRoute(
      'POST',
      r'/api/documents/post_document/',
      'add_document',
      (f, o, m, u) => f._postDocument(o),
    ),
    _NgxRoute(
      'GET',
      r'/api/tags/',
      'view_tag',
      (f, o, m, u) => f._page(o, [
        for (final t in f.tags)
          if (o.uri.queryParameters['name__iexact'] case final name
              when name == null || name.toLowerCase() == t.name.toLowerCase())
            {
              ..._item(t, f.documents.where((d) => d.tags.contains(t.id))),
              'color': t.color ?? '#a6cee3',
              'parent': t.parent,
              'children': f._children(t.id),
            },
      ]),
    ),
    _NgxRoute(
      'GET',
      r'/api/correspondents/',
      'view_correspondent',
      (f, o, m, u) => f._page(o, [
        for (final c in f.correspondents)
          _item(c, f.documents.where((d) => d.correspondent == c.id)),
      ]),
    ),
    _NgxRoute(
      'GET',
      r'/api/document_types/',
      'view_documenttype',
      (f, o, m, u) => f._page(o, [
        for (final t in f.documentTypes)
          _item(t, f.documents.where((d) => d.documentType == t.id)),
      ]),
    ),
    _NgxRoute(
      'GET',
      r'/api/storage_paths/',
      'view_storagepath',
      (f, o, m, u) => f._page(o, [
        for (final p in f.storagePaths)
          _item(p, f.documents.where((d) => d.storagePath == p.id)),
      ]),
    ),
    _NgxRoute(
      'GET',
      r'/api/custom_fields/',
      'view_customfield',
      (f, o, m, u) => f._page(o, [
        for (final c in f.customFields)
          {
            'id': c.id,
            'name': c.name,
            'data_type': c.dataType ?? 'string',
            'extra_data': c.extraData ?? const {'select_options': <Object?>[]},
            'document_count': f.documents
                .where((d) => d.customFields.any((v) => v['field'] == c.id))
                .length,
          },
      ]),
    ),
  ];

  static (_NgxRoute, RegExpMatch)? _routeFor(String method, String path) {
    for (final route in _routes) {
      if (route.method != method) continue;
      if (route.pattern.firstMatch(path) case final match?) {
        return (route, match);
      }
    }
    return null;
  }

  static Map<String, Object?> _item(
    FakeNgxItem item,
    Iterable<FakeNgxDocument> documents,
  ) => {
    'id': item.id,
    'slug': item.name.toLowerCase(),
    'name': item.name,
    'match': '',
    'matching_algorithm': 6,
    'is_insensitive': true,
    'document_count': documents.length,
    'owner': 1,
    'user_can_change': item.userCanChange,
  };

  /// The children of tag [id] as Paperless-ngx 3.x nests them.
  List<Map<String, Object?>> _children(int id) => [
    for (final t in tags)
      if (t.parent == id)
        {'id': t.id, 'name': t.name, 'children': _children(t.id)},
  ];

  ResponseBody _ui(FakeNgxUser user) => _json(200, {
    'user': {
      'id': user.id,
      'username': user.username,
      'is_staff': user.isSuperuser,
      'is_superuser': user.isSuperuser,
      'groups': const <Object?>[],
      if (user.firstName.isNotEmpty) 'first_name': user.firstName,
      if (user.lastName.isNotEmpty) 'last_name': user.lastName,
    },
    'settings': uiSettings,
    // Django's `get_all_permissions()` names them `app_label.codename`;
    // Paperless-ngx drops the label: `re.sub(r"^\w+.", "", perm)`.
    'permissions': [
      for (final p
          in user.isSuperuser ? allNgxDocumentPermissions : user.permissions)
        (p.contains('.') ? p : 'documents.$p').replaceFirst(
          RegExp(r'^\w+.'),
          '',
        ),
    ],
  });

  /// `GET /api/documents/`: the filters, full-text `query` and `ordering`
  /// the app sends, as Paperless-ngx's filter set names them in API v9.
  /// `created` is a plain date there, so `created__date__*` is refused.
  ResponseBody _documentList(RequestOptions options) {
    final params = options.uri.queryParameters;
    if (params.keys.any((k) => k.startsWith('created__date__'))) {
      return _json(400, {
        'created': ['Unsupported lookup "date" for DateField.'],
      });
    }
    List<int> ids(String key) => [
      for (final part in (params[key] ?? '').split(','))
        ?int.tryParse(part.trim()),
    ];
    String day(String value) => value.substring(0, 10);
    bool within(String value, String from, String to) =>
        (params[from] == null || value.compareTo(params[from]!) >= 0) &&
        (params[to] == null || value.compareTo(params[to]!) <= 0);
    final query = params['query']?.trim().toLowerCase() ?? '';
    final allTags = ids('tags__id__all');
    final anyTags = ids('tags__id__in');
    final noTags = ids('tags__id__none');
    final notCorrespondents = ids('correspondent__id__none');
    final titleContains = params['title__icontains']?.toLowerCase();
    final correspondents = ids('correspondent__id__in');
    final types = ids('document_type__id__in');
    final paths = ids('storage_path__id__in');
    final only = ids('id__in');
    final checksum = params['checksum__iexact']?.toLowerCase();
    final matches = [
      for (final d in documents)
        if ((only.isEmpty || only.contains(d.id)) &&
            (checksum == null || d.checksum?.toLowerCase() == checksum) &&
            (query.isEmpty ||
                d.title.toLowerCase().contains(query) ||
                d.content.toLowerCase().contains(query)) &&
            allTags.every(d.tags.contains) &&
            (anyTags.isEmpty || d.tags.any(anyTags.contains)) &&
            !d.tags.any(noTags.contains) &&
            !notCorrespondents.contains(d.correspondent) &&
            (titleContains == null ||
                d.title.toLowerCase().contains(titleContains)) &&
            (params['created__gt'] == null ||
                d.created.compareTo(params['created__gt']!) > 0) &&
            (params['created__lt'] == null ||
                d.created.compareTo(params['created__lt']!) < 0) &&
            (correspondents.isEmpty ||
                correspondents.contains(d.correspondent)) &&
            (types.isEmpty || types.contains(d.documentType)) &&
            (paths.isEmpty || paths.contains(d.storagePath)) &&
            within(d.created, 'created__gte', 'created__lte') &&
            within(day(d.added), 'added__date__gte', 'added__date__lte'))
          d,
    ];
    if (params['ordering'] case final ordering?) {
      final descending = ordering.startsWith('-');
      final field = descending ? ordering.substring(1) : ordering;
      String key(FakeNgxDocument d) => switch (field) {
        'created' => d.created,
        'added' => d.added,
        'title' => d.title.toLowerCase(),
        _ => '${d.id}'.padLeft(9, '0'),
      };
      matches.sort((a, b) {
        final order = key(a).compareTo(key(b));
        return descending ? -order : order;
      });
    }
    final v10 = _servedApiVersion >= 10;
    return _page(
      options,
      // API v10 drops `all` and inlines `selection_data` on request.
      ids: v10 ? null : [for (final d in matches) d.id],
      selectionData:
          v10 && options.uri.queryParameters['include_selection_data'] == 'true'
          ? _selectionCounts({for (final d in matches) d.id})
          : null,
      [
        for (final d in matches)
          {
            ...d.toJson(),
            if (query.isNotEmpty)
              '__search_hit__': {
                'score': 1.0,
                'rank': 0,
                'highlights': d.content.toLowerCase().contains(query)
                    ? 'found <span class="match">$query</span> here'
                    : '',
              },
          },
      ],
    );
  }

  /// `PATCH /api/documents/<id>/`: applies the fields sent. The answer
  /// carries `permissions` instead of `user_can_change`, as Paperless-ngx's
  /// does.
  ResponseBody _patchDocument(RequestOptions options, FakeNgxDocument d) {
    if (!d.userCanChange) return _noPermission();
    final body = _jsonBody(options);
    List<int>? ids(Object? value) =>
        value is List ? [for (final v in value) v as int] : null;
    // Paperless-ngx saves nothing when one value is refused.
    if (body['custom_fields'] case final List fields) {
      final errors = [for (final item in fields) _customFieldError(item)];
      if (errors.any((e) => e.isNotEmpty)) {
        return _json(400, {'custom_fields': errors});
      }
      d.customFields = [
        for (final item in fields.cast<Map<Object?, Object?>>())
          {'field': item['field'], 'value': item['value']},
      ];
    }
    if (body['title'] case final String title) d.title = title;
    if (body['created'] case final String created) d.created = created;
    if (body.containsKey('correspondent')) {
      d.correspondent = body['correspondent'] as int?;
    }
    if (body.containsKey('document_type')) {
      d.documentType = body['document_type'] as int?;
    }
    if (body.containsKey('storage_path')) {
      d.storagePath = body['storage_path'] as int?;
    }
    if (ids(body['tags']) case final tags?) d.tags = tags;
    final json = d.toJson()
      ..remove('user_can_change')
      ..['permissions'] = const {
        'view': {'users': <int>[], 'groups': <int>[]},
        'change': {'users': <int>[], 'groups': <int>[]},
      };
    return _json(200, json);
  }

  /// The DRF error of one `custom_fields` item, as
  /// `CustomFieldInstanceSerializer` validates it; empty when it is valid.
  Map<String, Object?> _customFieldError(Object? item) {
    if (item is! Map || item['field'] is! int) {
      return {
        'field': ['This field is required.'],
      };
    }
    final field = customFields.where((f) => f.id == item['field']).firstOrNull;
    if (field == null) {
      return {
        'field': ['Invalid pk "${item['field']}" - object does not exist.'],
      };
    }
    final value = item['value'];
    if (value == null) return const {};
    if (rejectCustomFieldIds.contains(field.id)) {
      return {
        'value': ['Not allowed.'],
      };
    }
    final valid = switch (field.dataType) {
      'string' => value is String && value.length <= 128,
      'longtext' => value is String,
      'url' =>
        value is String &&
            (value.isEmpty || RegExp(r'^https?://[^\s/]+\S*$').hasMatch(value)),
      'date' =>
        value is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value),
      'boolean' => value is bool,
      'integer' => value is int && value >= -2147483648 && value <= 2147483647,
      'float' => value is num,
      'monetary' =>
        value is String &&
            RegExp(r'^([A-Z]{3})?-?\d+(\.\d{1,2})?$').hasMatch(value) &&
            (!RegExp('^[A-Z]{3}').hasMatch(value) || value.contains('.')),
      'select' =>
        value is String &&
            ((field.extraData?['select_options'] as List?) ?? const []).any(
              (o) => o is Map && o['id'] == value,
            ),
      'documentlink' => value is List && value.every((id) => id is int),
      _ => false,
    };
    return valid
        ? const {}
        : {
            'value': ['Enter a valid value.'],
          };
  }

  ResponseBody _deleteDocument(FakeNgxDocument d) {
    if (!d.userCanDelete) return _noPermission();
    documents = [
      for (final other in documents)
        if (other.id != d.id) other,
    ];
    trashed.add(d..deletedAt = deletionTime);
    return ResponseBody.fromString('', 204);
  }

  /// `POST /api/{tags,correspondents,document_types}/`.
  Map<String, Object?> _savedViewJson(FakeNgxSavedView view, FakeNgxUser u) => {
    'id': view.id,
    'name': view.name,
    if (_servedApiVersion < 10) ...{
      'show_on_dashboard': false,
      'show_in_sidebar': view.showInSidebar,
    },
    'sort_field': view.sortField,
    'sort_reverse': view.sortReverse,
    'filter_rules': [
      for (final (type, value) in view.rules)
        {'rule_type': type, 'value': value},
    ],
    'page_size': null,
    'display_mode': null,
    'display_fields': null,
    'owner': u.id,
    'user_can_change': view.userCanChange,
  };

  /// Saved View [m]'s id passed to [answer]; 404 when there is none, 403
  /// when the user may not change it.
  ResponseBody _savedView(
    RegExpMatch m,
    ResponseBody Function(FakeNgxSavedView view) answer,
  ) {
    final id = int.parse(m.group(1)!);
    final view = savedViews.where((v) => v.id == id).firstOrNull;
    if (view == null) return _json(404, {'detail': 'No SavedView matches.'});
    if (!view.userCanChange) {
      return _json(403, {
        'detail': 'You do not have permission to perform this action.',
      });
    }
    return answer(view);
  }

  /// `POST /api/saved_views/`; API v9 needs `show_on_dashboard` and
  /// `show_in_sidebar`.
  ResponseBody _createSavedView(RequestOptions options, FakeNgxUser user) {
    final body = _jsonBody(options);
    final name = body['name'];
    if (name is! String || name.trim().isEmpty) {
      return _json(400, {
        'name': ['This field may not be blank.'],
      });
    }
    if (_servedApiVersion < 10 &&
        (body['show_on_dashboard'] is! bool ||
            body['show_in_sidebar'] is! bool)) {
      return _json(400, {
        'show_on_dashboard': ['This field is required.'],
      });
    }
    final rules = body['filter_rules'];
    final view = FakeNgxSavedView(
      id: savedViews.fold(100, (max, v) => v.id > max ? v.id : max) + 1,
      name: name,
      rules: [
        if (rules is List)
          for (final rule in rules.cast<Map<String, Object?>>())
            (rule['rule_type']! as int, rule['value'] as String?),
      ],
      sortField: body['sort_field'] as String?,
      sortReverse: body['sort_reverse'] == true,
      showInSidebar: body['show_in_sidebar'] == true,
    );
    savedViews = [...savedViews, view];
    return _json(201, _savedViewJson(view, user));
  }

  ResponseBody _createItem(String path, RequestOptions options) {
    final body = _jsonBody(options);
    final name = body['name'];
    if (name is! String || name.trim().isEmpty) {
      return _json(400, {
        'name': ['This field may not be blank.'],
      });
    }
    if (_items(path).any((i) => i.name == name)) return _uniqueViolation();
    (created[path] ??= []).add(body);
    final all = [...tags, ...correspondents, ...documentTypes];
    final item = FakeNgxItem(
      id: all.fold(100, (max, i) => i.id > max ? i.id : max) + 1,
      name: name,
      color: body['color'] as String?,
    );
    _setItems(path, [..._items(path), item]);
    return _json(201, _item(item, const []));
  }

  /// When set, every notes request answers 200 with `{"error": …}`, as
  /// Paperless-ngx does for some failures.
  String? notesError;

  ResponseBody _notes(FakeNgxDocument d) => notesError != null
      ? _json(200, {'error': notesError})
      : _json(200, [for (final n in d.notes) n.toJson()]);

  /// Adding needs the change permission on the Document.
  ResponseBody _addNote(
    RequestOptions options,
    FakeNgxDocument d,
    FakeNgxUser user,
  ) {
    if (notesError != null) return _notes(d);
    if (!d.userCanChange) {
      return _html(403, 'Insufficient permissions to create notes');
    }
    final text = _jsonBody(options)['note'];
    if (text is! String || text.isEmpty) {
      return _json(400, {'error': 'Note text is required'});
    }
    final all = [for (final doc in documents) ...doc.notes];
    d.notes = [
      FakeNgxNote(
        id: all.fold(100, (max, n) => n.id > max ? n.id : max) + 1,
        note: text,
        created: '2026-12-10T09:00:00.000000+01:00',
        userId: user.id,
        username: user.username,
        firstName: user.firstName,
        lastName: user.lastName,
      ),
      ...d.notes,
    ];
    return _notes(d);
  }

  /// `DELETE …/notes/?id=<noteId>`; needs the change permission on the
  /// Document.
  ResponseBody _deleteNote(RequestOptions options, FakeNgxDocument d) {
    if (notesError != null) return _notes(d);
    if (!d.userCanChange) {
      return _html(403, 'Insufficient permissions to delete notes');
    }
    final id = int.tryParse(options.uri.queryParameters['id'] ?? '');
    d.notes = [
      for (final n in d.notes)
        if (n.id != id) n,
    ];
    return _notes(d);
  }

  /// The answer `POST /api/documents/chat/` streams, one network chunk per
  /// entry, when [chatStream] is null.
  List<String> chatChunks = ['You paid 40 EUR.'];

  /// When set, a chat answer streams the chunks the test adds here and ends
  /// when the test closes it.
  StreamController<String>? chatStream;

  /// How many chat answers the app cancelled before they ended.
  int chatCancellations = 0;

  /// The JSON bodies of the chat questions, in order.
  final List<Map<String, Object?>> chatQuestions = [];

  /// `POST /api/documents/chat/`: its refusals are plain text sent as HTML,
  /// and its stream carries bare text without event framing. Only JSON can
  /// be negotiated, so `Accept: text/event-stream` is refused.
  ResponseBody _chat(RequestOptions options) {
    if (!(_header(options, 'accept') ?? '').contains('application/json')) {
      return _json(406, {
        'detail': 'Could not satisfy the request Accept header.',
      });
    }
    if (uiSettings['ai_enabled'] != true) {
      return _html(400, 'AI is required for this feature');
    }
    final body = _jsonBody(options);
    chatQuestions.add(body);
    if ((body['q'] as String).length > 4000) {
      return _json(400, {
        'q': ['Ensure this field has no more than 4000 characters.'],
      });
    }
    if (body['document_id'] case final int id) {
      final document = documents.where((d) => d.id == id).firstOrNull;
      if (document == null) return _html(400, 'Document not found');
      if (!document.userCanView) return _html(403, 'Insufficient permissions');
    }
    final chunks = chatStream?.stream ?? Stream.fromIterable(chatChunks);
    var ended = false;
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      onListen: () {
        final subscription = chunks.listen(
          (text) => out.add(utf8.encode(text)),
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
          if (!ended) chatCancellations++;
          return subscription.cancel();
        };
      },
    );
    return ResponseBody(
      out.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  /// The bytes `POST /api/documents/bulk_download/` sends when
  /// [zipDownloadStream] is null: an empty ZIP archive (its end record).
  Uint8List zipDownloadBytes = Uint8List.fromList([
    0x50, 0x4B, 0x05, 0x06, //
    ...List.filled(18, 0),
  ]);

  /// The filename in `Content-Disposition` of ZIP downloads, as
  /// Paperless-ngx names it.
  String zipDownloadFileName = 'documents.zip';

  /// When set, `bulk_download` streams the chunks the test adds here and
  /// ends when the test closes it.
  StreamController<Uint8List>? zipDownloadStream;

  /// The `Content-Length` announced for [zipDownloadStream], if any.
  int? zipDownloadLength;

  /// How many ZIP downloads the app cancelled before they ended.
  int zipDownloadCancellations = 0;

  /// `POST /api/documents/bulk_download/`: 403 when the user may not view
  /// one of the Documents, else the ZIP.
  ResponseBody _bulkDownload(RequestOptions options) {
    final body = _jsonBody(options);
    final ids = [for (final id in body['documents'] as List) id as int];
    final docs = [
      for (final id in ids) ?documents.where((d) => d.id == id).firstOrNull,
    ];
    if (docs.length != ids.length || docs.any((d) => !d.userCanView)) {
      return _json(403, {'detail': 'Insufficient permissions'});
    }
    final chunks = zipDownloadStream?.stream ?? Stream.value(zipDownloadBytes);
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
        if (zipDownloadStream == null
                ? zipDownloadBytes.length
                : zipDownloadLength
            case final length?)
          Headers.contentLengthHeader: ['$length'],
        'content-disposition': ['attachment; filename="$zipDownloadFileName"'],
      },
    );
  }

  /// The Share Links, oldest first.
  List<FakeNgxShareLink> shareLinks = [];

  /// The time against which links count as expired, and the `created` of
  /// new ones.
  DateTime shareLinkNow = DateTime.utc(2026, 12, 10, 12);

  /// Whether Share Links name their Document's title, as on 3.x.
  bool shareLinkTitles = false;

  Map<String, Object?> _shareLinkJson(
    FakeNgxShareLink l, {
    required bool withDocument,
  }) => {
    'id': l.id,
    'created': l.created,
    'expiration': l.expiration,
    'slug': l.slug,
    'file_version': l.fileVersion,
    if (withDocument) 'document': l.document,
    if (withDocument && shareLinkTitles)
      'document_title': [
        for (final d in documents)
          if (d.id == l.document) d.title,
      ].firstOrNull,
  };

  ResponseBody _createShareLink(RequestOptions options) {
    final body = _jsonBody(options);
    final document = body['document'];
    final d = documents.where((d) => d.id == document).firstOrNull;
    if (d == null) {
      return _json(400, {
        'document': ['Invalid pk "$document" - object does not exist.'],
      });
    }
    final link = FakeNgxShareLink(
      id: shareLinks.fold(100, (max, l) => l.id > max ? l.id : max) + 1,
      document: d.id,
      slug: 'slug${shareLinks.length + 1}',
      created: shareLinkNow.toIso8601String(),
      expiration: body['expiration'] as String?,
      fileVersion: body['file_version'] as String? ?? 'archive',
    );
    shareLinks = [...shareLinks, link];
    return _json(201, _shareLinkJson(link, withDocument: true));
  }

  ResponseBody _deleteShareLink(int id) {
    if (!shareLinks.any((l) => l.id == id)) {
      return _json(404, {'detail': 'No ShareLink matches the given query.'});
    }
    shareLinks = [
      for (final l in shareLinks)
        if (l.id != id) l,
    ];
    return ResponseBody.fromString('', 204);
  }

  /// Only links that still work; needs the change permission on the
  /// Document.
  ResponseBody _documentShareLinks(FakeNgxDocument d) {
    if (!d.userCanChange) return _noPermission();
    return _json(200, [
      for (final l in shareLinks.reversed)
        if (l.document == d.id &&
            (l.expiration == null ||
                DateTime.parse(l.expiration!).isAfter(shareLinkNow)))
          _shareLinkJson(l, withDocument: false),
    ]);
  }

  /// `POST /api/trash/`: `restore` or `empty` the given Documents, or with
  /// no `documents` empty every Document of the user. All or nothing: 400
  /// when a Document is not in the trash or not the user's.
  ResponseBody _trashAction(RequestOptions options, FakeNgxUser user) {
    final body = _jsonBody(options);
    final mine = [
      for (final d in trashed)
        if (d.owner == null || d.owner == user.id) d,
    ];
    final raw = body['documents'];
    final ids = raw is List ? [for (final id in raw) id as int] : null;
    final targets = ids == null
        ? mine
        : [for (final id in ids) ?mine.where((d) => d.id == id).firstOrNull];
    if (ids != null && targets.length != ids.length) {
      return _json(400, {
        'documents': ['Some documents in the list have not yet been deleted.'],
      });
    }
    switch (body['action']) {
      case 'restore':
        for (final d in targets) {
          d.deletedAt = null;
        }
        documents = [...documents, ...targets];
      case 'empty':
        break;
      default:
        return _json(400, {
          'action': ['"${body['action']}" is not a valid choice.'],
        });
    }
    final gone = {for (final d in targets) d.id};
    trashed = [
      for (final d in trashed)
        if (!gone.contains(d.id)) d,
    ];
    return _json(200, {
      'result': 'OK',
      'doc_ids': [for (final d in targets) d.id],
    });
  }

  /// `POST /api/documents/selection_data/`: how many of the given Documents
  /// carry each tag, correspondent and document type (every item listed,
  /// also with 0).
  ResponseBody _selectionData(RequestOptions options) {
    final raw = _jsonBody(options)['documents'];
    return _json(
      200,
      _selectionCounts(
        raw is List ? {for (final id in raw) id as int} : <int>{},
      ),
    );
  }

  Map<String, Object?> _selectionCounts(Set<int> ids) {
    final docs = [
      for (final d in documents)
        if (ids.contains(d.id)) d,
    ];
    List<Map<String, int>> counts(
      List<FakeNgxItem> items,
      bool Function(FakeNgxDocument d, int id) has,
    ) => [
      for (final i in items)
        {'id': i.id, 'document_count': docs.where((d) => has(d, i.id)).length},
    ];
    return {
      'selected_tags': counts(tags, (d, id) => d.tags.contains(id)),
      'selected_correspondents': counts(
        correspondents,
        (d, id) => d.correspondent == id,
      ),
      'selected_document_types': counts(
        documentTypes,
        (d, id) => d.documentType == id,
      ),
      'selected_storage_paths': counts(
        storagePaths,
        (d, id) => d.storagePath == id,
      ),
      'selected_custom_fields': const <Object?>[],
    };
  }

  /// The bodies of each `POST /api/documents/bulk_edit/`, in order.
  final List<Map<String, Object?>> bulkEdits = [];

  /// `POST /api/documents/bulk_edit/`: all or nothing. Paperless-ngx 3.x
  /// runs it as a task and answers with its id; 2.x answers when done.
  ResponseBody _bulkEdit(RequestOptions options, FakeNgxUser user) {
    final body = _jsonBody(options);
    bulkEdits.add(body);
    if (body['method'] == 'merge') {
      final params = body['parameters'] as Map;
      return _merge(
        body['documents'] as List,
        metadataDocument: params['metadata_document_id'],
        deleteOriginals: params['delete_originals'] == true,
        archiveFallback: params['archive_fallback'] == true,
        user: user,
      );
    }
    if (body['method'] == 'edit_pdf') {
      final params = body['parameters'] as Map;
      return _editPdf(
        body['documents'] as List,
        params['operations'],
        updateDocument: params['update_document'] == true,
        deleteOriginal: params['delete_original'] == true,
        user: user,
      );
    }
    final ids = [for (final id in body['documents'] as List) id as int];
    final params = body['parameters'] as Map;
    final docs = [
      for (final id in ids) ?documents.where((d) => d.id == id).firstOrNull,
    ];
    if (docs.length != ids.length) {
      return _json(400, {
        'documents': ['Some documents do not exist.'],
      });
    }
    if (docs.any((d) => !d.userCanChange)) {
      return _json(403, {'detail': 'Insufficient permissions'});
    }
    bool known(List<FakeNgxItem> items, Object? id) =>
        id == null || items.any((i) => i.id == id);
    switch (body['method']) {
      case 'modify_tags':
        final add = [for (final id in params['add_tags'] as List) id as int];
        final remove = [
          for (final id in params['remove_tags'] as List) id as int,
        ];
        if (!add.every((id) => known(tags, id))) {
          return _json(400, {
            'parameters': ["Some tags in add_tags don't exist."],
          });
        }
        for (final d in docs) {
          d.tags = [
            for (final id in d.tags)
              if (!remove.contains(id)) id,
            for (final id in add)
              if (!d.tags.contains(id)) id,
          ];
        }
      case 'set_correspondent':
        final id = params['correspondent'] as int?;
        if (!known(correspondents, id)) {
          return _json(400, {
            'parameters': ['Correspondent does not exist.'],
          });
        }
        for (final d in docs) {
          d.correspondent = id;
        }
      case 'set_document_type':
        final id = params['document_type'] as int?;
        if (!known(documentTypes, id)) {
          return _json(400, {
            'parameters': ['Document type does not exist.'],
          });
        }
        for (final d in docs) {
          d.documentType = id;
        }
      case 'set_storage_path':
        final id = params['storage_path'] as int?;
        if (!known(storagePaths, id)) {
          return _json(400, {
            'parameters': ['Storage path does not exist.'],
          });
        }
        for (final d in docs) {
          d.storagePath = id;
        }
      default:
        return _json(400, {
          'method': ['"${body['method']}" is not a valid choice.'],
        });
    }
    return _json(200, {
      'result': 'OK',
      if (version.startsWith('3.')) 'task_id': 'bulk-${bulkEdits.length}',
    });
  }

  /// The bodies of each `PATCH` of a tag, correspondent or document type,
  /// by list path.
  final Map<String, List<Map<String, Object?>>> patched = {};

  ResponseBody _patchItem(String path, int id, RequestOptions options) {
    final item = _items(path).where((i) => i.id == id).firstOrNull;
    if (item == null) return _json(404, {'detail': 'Not found.'});
    if (!item.userCanChange) return _noPermission();
    final body = _jsonBody(options);
    final name = body['name'] as String? ?? item.name;
    if (_items(path).any((i) => i.id != id && i.name == name)) {
      return _uniqueViolation();
    }
    (patched[path] ??= []).add(body);
    final updated = item.renamed(name, color: body['color'] as String?);
    _setItems(path, [for (final i in _items(path)) i.id == id ? updated : i]);
    return _json(200, _item(updated, const []));
  }

  /// Deletes the item; a tag takes its child tags with it, as on
  /// Paperless-ngx 3.x.
  ResponseBody _deleteItem(String path, int id) {
    final item = _items(path).where((i) => i.id == id).firstOrNull;
    if (item == null) return _json(404, {'detail': 'Not found.'});
    if (!item.userCanChange) return _noPermission();
    final gone = {id};
    var grew = true;
    while (grew) {
      final before = gone.length;
      gone.addAll([
        for (final i in _items(path))
          if (i.parent != null && gone.contains(i.parent)) i.id,
      ]);
      grew = gone.length > before;
    }
    _setItems(path, [
      for (final i in _items(path))
        if (!gone.contains(i.id)) i,
    ]);
    return ResponseBody.fromString('', 204);
  }

  List<FakeNgxItem> _items(String path) => switch (path) {
    '/api/tags/' => tags,
    '/api/correspondents/' => correspondents,
    _ => documentTypes,
  };

  void _setItems(String path, List<FakeNgxItem> items) {
    switch (path) {
      case '/api/tags/':
        tags = items;
      case '/api/correspondents/':
        correspondents = items;
      default:
        documentTypes = items;
    }
  }

  static ResponseBody _uniqueViolation() =>
      _json(400, {'error': 'Object violates owner / name unique constraint'});

  static ResponseBody _noPermission() => _json(403, {
    'detail': 'You do not have permission to perform this action.',
  });

  ResponseBody _document(
    RegExpMatch match,
    ResponseBody Function(FakeNgxDocument document) answer,
  ) {
    final id = int.parse(match.group(1)!);
    final document = documents.where((d) => d.id == id).firstOrNull;
    if (document == null) {
      return _json(404, {'detail': 'No Document matches the given query.'});
    }
    return answer(document);
  }

  /// One page of [all]: `page` (from 1) and `page_size` (default 25), with
  /// absolute `next` and `previous` links like DRF's page pagination.
  /// One page of [all]; [ids] become `all`, as document lists send it.
  ResponseBody _page(
    RequestOptions options,
    List<Object?> all, {
    List<int>? ids,
    Map<String, Object?>? selectionData,
  }) {
    final params = options.uri.queryParameters;
    final size = int.tryParse(params['page_size'] ?? '') ?? 25;
    final page = int.tryParse(params['page'] ?? '') ?? 1;
    final pages = all.isEmpty ? 1 : (all.length / size).ceil();
    if (size < 1 || page < 1 || page > pages) {
      return _json(404, {'detail': 'Invalid page.'});
    }
    String link(int p) => options.uri
        .replace(queryParameters: {...params, 'page': '$p'})
        .toString();
    final start = (page - 1) * size;
    return _json(200, {
      'count': all.length,
      'next': page < pages ? link(page + 1) : null,
      'previous': page > 1 ? link(page - 1) : null,
      'all': ?ids,
      'selection_data': ?selectionData,
      'results': all.sublist(start, (start + size).clamp(0, all.length)),
    });
  }

  /// When set, every `post_document` fails this way before a task starts.
  FakeUploadFailure? failUploads;

  ResponseBody _postDocument(RequestOptions options) {
    if (failUploads case final failure?) return failure.answer(options);
    final form = options.data;
    if (form is! FormData) {
      return _json(400, {
        'document': ['No file was submitted.'],
      });
    }
    final file = form.files
        .where((entry) => entry.key == 'document')
        .firstOrNull
        ?.value;
    if (file == null) {
      return _json(400, {
        'document': ['No file was submitted.'],
      });
    }
    final type = file.contentType?.mimeType;
    if (type == null || !supportedUploadTypes.contains(type)) {
      return _json(400, {
        'document': ['Unsupported mime type $type'],
      });
    }
    final fields = <String, List<String>>{};
    for (final f in form.fields) {
      (fields[f.key] ??= []).add(f.value);
    }
    for (final raw in fields['tags'] ?? <String>[]) {
      if (!tags.any((t) => '${t.id}' == raw)) {
        return _json(400, {
          'tags': ['Invalid pk "$raw" - object does not exist.'],
        });
      }
    }
    final taskId =
        '00000000-0000-4000-8000-${'${_nextTask++}'.padLeft(12, '0')}';
    uploads.add(
      FakeNgxUpload(
        fileName: file.filename ?? '',
        contentType: file.contentType?.mimeType,
        length: file.length,
        fields: fields,
        taskId: taskId,
        bytes: _filePart(form.boundary, 'document'),
      ),
    );
    tasks[taskId] = {
      'id': tasks.length + 1,
      'task_id': taskId,
      'task_file_name': file.filename,
      'type': 'file',
      'status': 'PENDING',
      'result': null,
      'acknowledged': false,
      'related_document': null,
    };
    if (loseNextUploadAnswer) {
      loseNextUploadAnswer = false;
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Connection closed while receiving data',
      );
    }
    if (nextUploadGatewayError case final status?) {
      nextUploadGatewayError = null;
      return ResponseBody.fromString(
        '<html><body>Gateway error</body></html>',
        status,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      );
    }
    return _json(200, taskId);
  }

  /// The content of the multipart file field [name] in the request being
  /// answered.
  Uint8List _filePart(String boundary, String name) {
    final body = _multipartBody ?? Uint8List(0);
    final text = latin1.decode(body);
    final start = text.indexOf('name="$name"');
    if (start < 0) return Uint8List(0);
    final from = text.indexOf('\r\n\r\n', start) + 4;
    final to = text.indexOf('\r\n--$boundary', from);
    return Uint8List.sublistView(body, from, to);
  }

  /// Each file `update_version` took, in order.
  final List<({int document, String fileName, Uint8List bytes})>
  versionUploads = [];

  /// The status its task ends with; null keeps it pending.
  String? versionTaskStatus = 'SUCCESS';

  /// The Document its task names as already holding the file.
  int? versionDuplicateOf;

  /// `POST /api/documents/<id>/update_version/`: 3.x only.
  ResponseBody _updateVersion(RequestOptions options, FakeNgxDocument d) {
    final form = options.data;
    if (_major < 3) return _json(404, {'detail': 'Not found.'});
    if (form is! FormData || form.files.firstOrNull?.key != 'document') {
      return _json(400, {
        'document': ['No file was submitted.'],
      });
    }
    versionUploads.add((
      document: d.id,
      fileName: form.files.first.value.filename ?? '',
      bytes: _filePart(form.boundary, 'document'),
    ));
    final taskId =
        '00000000-0000-4000-8000-${'${_nextTask++}'.padLeft(12, '0')}';
    tasks[taskId] = {
      'id': tasks.length + 1,
      'task_id': taskId,
      'type': 'file',
      'status': versionTaskStatus ?? 'PENDING',
      'result': null,
      'acknowledged': false,
      'related_document': null,
      'duplicate_of': versionDuplicateOf,
    };
    return _json(200, taskId);
  }

  /// Each page edit (`edit_pdf`, by either endpoint), in order: the
  /// Document, its `operations` and whether it replaces the Document
  /// (`update_document`) or makes new ones, deleting the original after.
  final List<
    ({
      int document,
      List<Object?> operations,
      bool updateDocument,
      bool deleteOriginal,
    })
  >
  pdfEdits = [];

  /// `POST /api/documents/edit_pdf/`: API v10 only (3.x).
  ResponseBody _editPdfEndpoint(RequestOptions options, FakeNgxUser user) {
    if (!apiVersions.contains(10)) {
      return _json(404, {'detail': 'Not found.'});
    }
    final body = _jsonBody(options);
    return _editPdf(
      body['documents'] as List,
      body['operations'],
      updateDocument: body['update_document'] == true,
      deleteOriginal: body['delete_original'] == true,
      user: user,
    );
  }

  /// `edit_pdf` on one Document. With `update_document` the Document must
  /// be owned by [user] (or a superuser): 3.x queues a task for the new
  /// version and answers with its id (the test finishes it with
  /// [finishTask]); 2.x replaces the original at once and answers without
  /// a task, the archived PDF following later ([makeArchive]). Without it
  /// the operations' `doc` parts become new Documents, which needs
  /// `add_document`, and `delete_original` ownership: queued as a task on
  /// 3.x, answered without one on 2.x.
  ResponseBody _editPdf(
    List<Object?> ids,
    Object? operations, {
    required bool updateDocument,
    required bool deleteOriginal,
    required FakeNgxUser user,
  }) {
    if (ids.length != 1) {
      return _json(400, {
        'non_field_errors': ['Edit PDF method only supports one document'],
      });
    }
    final document = documents.where((d) => d.id == ids.single).firstOrNull;
    if (document == null || operations is! List || operations.isEmpty) {
      return _json(400, {
        'operations': ['operations not specified'],
      });
    }
    final owns = user.isSuperuser || document.owner == user.id;
    if ((updateDocument || deleteOriginal) && !owns ||
        !updateDocument && !user.may('add_document')) {
      return _json(403, {'detail': 'Insufficient permissions'});
    }
    for (final op in operations) {
      final page = (op as Map)['page'] as int;
      if (page < 1 || page > document.pageCount) {
        return _json(400, {
          'operations': [
            'Page $page is out of bounds for document with '
                '${document.pageCount} pages.',
          ],
        });
      }
    }
    pdfEdits.add((
      document: document.id,
      operations: operations,
      updateDocument: updateDocument,
      deleteOriginal: deleteOriginal,
    ));
    if (_major >= 3) {
      final taskId = 'edit-${pdfEdits.length}';
      tasks[taskId] = {
        'id': tasks.length + 1,
        'task_id': taskId,
        'task_file_name': '${document.title}.pdf',
        'type': 'file',
        'status': 'PENDING',
        'result': null,
        'acknowledged': false,
        'related_document': null,
      };
      return _json(200, {
        'result': 'OK',
        if (!withoutTaskId) 'task_id': taskId,
      });
    }
    if (updateDocument) {
      document.pageCount = operations.length;
    } else {
      // The parts, as the 2.x consumer adds them shortly after.
      if (deleteOriginal) trashed.add(document);
      final parts = {for (final op in operations) (op as Map)['doc'] ?? 0};
      var next = documents.fold(0, (max, d) => d.id > max ? d.id : max);
      documents = [
        for (final (i, _) in parts.indexed)
          FakeNgxDocument(
            id: ++next,
            title: '${document.title}_${i + 1}',
            owner: user.id,
          ),
        for (final d in documents)
          if (!deleteOriginal || d.id != document.id) d,
      ];
    }
    return _json(200, {'result': 'OK'});
  }

  /// Whether 3.x leaves the task out of its answer to an edit, split or
  /// merge, which it still only queues.
  bool withoutTaskId = false;

  /// Whether the metadata of Documents tells no checksums.
  bool withoutChecksums = false;

  /// Each merge (by either endpoint), in order: the Documents in order,
  /// the one whose metadata the result takes, and the flags.
  final List<
    ({
      List<int> documents,
      Object? metadataDocument,
      bool deleteOriginals,
      bool archiveFallback,
    })
  >
  merges = [];

  /// `POST /api/documents/merge/`: API v10 only (3.x).
  ResponseBody _mergeEndpoint(RequestOptions options, FakeNgxUser user) {
    if (!apiVersions.contains(10)) {
      return _json(404, {'detail': 'Not found.'});
    }
    final body = _jsonBody(options);
    return _merge(
      body['documents'] as List,
      metadataDocument: body['metadata_document_id'],
      deleteOriginals: body['delete_originals'] == true,
      archiveFallback: body['archive_fallback'] == true,
      user: user,
    );
  }

  /// Merges Documents into a new one, which needs `add_document`; with
  /// `delete_originals` also `delete_document` and ownership of all. 3.x
  /// queues a task (finished by the test with [finishTask]); 2.x answers
  /// without one and adds the merged Document at once.
  ResponseBody _merge(
    List<Object?> ids, {
    required Object? metadataDocument,
    required bool deleteOriginals,
    required bool archiveFallback,
    required FakeNgxUser user,
  }) {
    final docs = [
      for (final id in ids) ?documents.where((d) => d.id == id).firstOrNull,
    ];
    if (ids.isEmpty || docs.length != ids.length) {
      return _json(400, {
        'documents': ['Some documents do not exist.'],
      });
    }
    final ownsAll = user.isSuperuser || docs.every((d) => d.owner == user.id);
    if (!user.may('add_document') ||
        deleteOriginals && (!ownsAll || !user.may('delete_document'))) {
      return _json(403, {'detail': 'Insufficient permissions'});
    }
    merges.add((
      documents: [for (final d in docs) d.id],
      metadataDocument: metadataDocument,
      deleteOriginals: deleteOriginals,
      archiveFallback: archiveFallback,
    ));
    if (_major >= 3) {
      final taskId = 'merge-${merges.length}';
      tasks[taskId] = {
        'id': tasks.length + 1,
        'task_id': taskId,
        'task_file_name': '${docs.first.title}.pdf',
        'type': 'file',
        'status': 'PENDING',
        'result': null,
        'acknowledged': false,
        'related_document': null,
      };
      return _json(200, {if (!withoutTaskId) 'task_id': taskId});
    }
    if (deleteOriginals) trashed.addAll(docs);
    final next = documents.fold(0, (max, d) => d.id > max ? d.id : max) + 1;
    documents = [
      FakeNgxDocument(
        id: next,
        title: '${docs.first.title} (merged)',
        pageCount: docs.fold(0, (sum, d) => sum + d.pageCount),
        owner: user.id,
      ),
      for (final d in documents)
        if (!deleteOriginals || !docs.contains(d)) d,
    ];
    return _json(200, {'result': 'OK'});
  }

  /// Paperless-ngx 2.x made the archived PDF of Document [id] again.
  void makeArchive(int id) {
    final document = documents.firstWhere((d) => d.id == id);
    document.archiveChecksum = '${document.archiveChecksum}+';
  }

  /// Consumes the upload of the task [taskId], as the Paperless-ngx
  /// consumer would: a file whose checksum a Document has is refused as its
  /// duplicate when [refusesDuplicates]; otherwise it becomes a new
  /// Document (owned by the uploader) and the task names it. Returns that
  /// Document, or null when refused.
  FakeNgxDocument? consumeTask(String taskId) {
    final upload = uploads.lastWhere((u) => u.taskId == taskId);
    final checksum = checksumOf(upload.bytes);
    final existing = documents.where((d) => d.checksum == checksum);
    if (refusesDuplicates && existing.isNotEmpty) {
      finishTaskAsDuplicate(taskId, existing.first.id);
      return null;
    }
    final name = upload.fileName;
    final document = FakeNgxDocument(
      id: _nextDocumentId++,
      title: name.contains('.')
          ? name.substring(0, name.lastIndexOf('.'))
          : name,
      originalFileName: name,
      mimeType: upload.contentType ?? 'application/pdf',
      owner: defaultUser.id,
      checksum: checksum,
    );
    documents.add(document);
    finishTask(
      taskId,
      relatedDocument: _major >= 3 ? document.id : '${document.id}',
    );
    return document;
  }

  /// `GET /api/tasks/?task_id=`: a plain list in API v9; in v10 a page
  /// with renamed fields and a lower-case status.
  ResponseBody _tasks(RequestOptions options) {
    final task = tasks[options.uri.queryParameters['task_id']];
    if (_servedApiVersion < 10) return _json(200, [?task]);
    return _page(options, [
      if (task != null)
        {
          'id': task['id'],
          'task_id': task['task_id'],
          'task_name': 'consume_file',
          'task_file_name': task['task_file_name'],
          'task_type': 'consume_file',
          'trigger_source': 'api_upload',
          'date_created': '2026-12-10T09:00:00Z',
          'status': '${task['status']}'.toLowerCase(),
          // v10 has no result text: a refused duplicate names the Document
          // it duplicates in result_data and related_document_ids.
          'result_data': switch (task['duplicate_of']) {
            final Object id => {
              'duplicate_of': id,
              'duplicate_in_trash': false,
            },
            _ => null,
          },
          'acknowledged': false,
          'related_document_ids': [
            if (task['duplicate_of'] ?? task['related_document']
                case final Object id)
              int.parse('$id'),
          ],
        },
    ]);
  }

  /// The tasks by UUID, as `GET /api/tasks/` lists them; an upload adds a
  /// `PENDING` one.
  final Map<String, Map<String, Object?>> tasks = {};

  /// Ends the task [taskId] with [status], its [result] text and the
  /// [relatedDocument] (a string on 2.x, a number on 3.x). API v10 serves
  /// no result text.
  void finishTask(
    String taskId, {
    String status = 'SUCCESS',
    String? result,
    Object? relatedDocument,
  }) {
    tasks[taskId] = {
      ...tasks[taskId]!,
      'status': status,
      'result': result,
      'related_document': relatedDocument,
    };
  }

  /// Ends the task [taskId] as Paperless-ngx refusing a duplicate of the
  /// Document [documentId]: v9 says so in the result text, v10 in
  /// `result_data.duplicate_of`.
  void finishTaskAsDuplicate(String taskId, int documentId) {
    final name = tasks[taskId]!['task_file_name'];
    tasks[taskId] = {
      ...tasks[taskId]!,
      'status': 'FAILURE',
      'result':
          '$name: Not consuming $name: It is a duplicate of document '
          '#$documentId',
      'duplicate_of': documentId,
    };
  }

  static Map<String, Object?> _jsonBody(RequestOptions options) {
    final data = options.data;
    if (data is Map<String, Object?>) return data;
    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, Object?>) return decoded;
    }
    return const {};
  }
}

class _NgxRoute {
  _NgxRoute(this.method, String path, this.permission, this.handle)
    : pattern = RegExp('^$path\$');

  final String method;
  final RegExp pattern;

  /// The global Django permission the route needs; null for none.
  final String? permission;
  final FutureOr<ResponseBody> Function(
    FakeNgxInstance fake,
    RequestOptions options,
    RegExpMatch match,
    FakeNgxUser user,
  )
  handle;
}

ResponseBody _json(
  int status,
  Object? body, {
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
    'vary': ['Accept, Cookie'],
    ...headers,
  },
);

ResponseBody _bytes(Uint8List bytes, String contentType) =>
    ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );

ResponseBody _html(int status, String body) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: ['text/html; charset=utf-8'],
  },
);

ResponseBody _redirect(int status, String location) => ResponseBody.fromString(
  '',
  status,
  headers: {
    'location': [location],
    Headers.contentTypeHeader: ['text/html; charset=utf-8'],
  },
);
