part of '../fake_instance.dart';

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
  /// session then names its `avatarUrl`, which serves
  /// [FakeInstance.avatarBytes].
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

/// Sign-in, two-factor, `/api/session` and the signed-in user.
mixin _Session on _FakeInstanceBase, _Metadata, _ShareLinks {
  /// False reports no `archive.capabilities.trash`, as an Instance without
  /// a Trash does: a delete there is for good.
  bool reportsTrash = true;

  /// Credentials accepted by `POST /api/auth/token`.
  String signInUsername = FakeInstance.validUsername;
  String signInPassword = FakeInstance.validPassword;

  /// False disables password sign-in (`login.password: false` and 403
  /// `password_login_disabled` on `POST /api/auth/token`).
  bool passwordLoginEnabled = true;

  /// `login.appSso` (4.10+): apps may sign in with single sign-on.
  bool appSso = false;

  /// `login.sso`: the label of the single sign-on button; null without
  /// single sign-on.
  String? ssoLabel;

  /// The username a single sign-on of an app signs in.
  String ssoUsername = FakeInstance.validUsername;

  final Map<String, ({String challenge, String deviceName})> _ssoCodes = {};
  int _nextSsoCode = 1;

  /// Runs a single sign-on of an app as the system browser would, for the
  /// sign-in page [url] the app opened: the user signs in at the provider
  /// and confirms the app. Returns the one-time code Paperless-AI sends
  /// back. Throws [StateError] for a page Paperless-AI would refuse.
  String authorizeApp(Uri url) {
    final q = url.queryParameters;
    if (url.path != '/api/auth/oidc/login' ||
        !appSso ||
        q['app'] != '1' ||
        q['redirect_uri'] != ssoRedirectUri ||
        q['code_challenge_method'] != 'S256' ||
        (q['code_challenge'] ?? '').length < 43 ||
        (q['state'] ?? '').isEmpty ||
        (q['device_name'] ?? '').isEmpty) {
      throw StateError('app sign-in refused: $url');
    }
    final code = 'sso-code-${_nextSsoCode++}';
    _ssoCodes[code] = (
      challenge: q['code_challenge']!,
      deviceName: q['device_name']!,
    );
    return code;
  }

  /// When true, `POST /api/auth/token` answers HTTP 429.
  bool signInRateLimited = false;

  /// Optional `Retry-After` seconds sent when [signInRateLimited] is true.
  int? signInRetryAfterSeconds;

  /// When true, `POST /api/auth/token` with username/password returns a 2FA
  /// challenge `{ twoFactor: true, ticket }` instead of issuing an API Key
  /// immediately.
  bool twoFactorRequired = false;

  /// Two-factor verification code accepted for pending 2FA tickets.
  String twoFactorCode = FakeInstance.validTwoFactorCode;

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
      'login': {
        'password': passwordLoginEnabled,
        'sso': ssoLabel ?? (appSso ? 'Sign in with SSO' : null),
        'appSso': appSso,
      },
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
        'libraries': builtinHasLibraries,
        'fullChangeLog': true,
        if (reportsTrash) 'trash': 'native',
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
        if (reportsTrash) 'trash': 'external',
        'externalLink': true,
        'manageMetadata': manageMetadata,
      },
      'trashUrl': 'https://paperless.example/trash',
      'shareLinks': ?shareLinks,
      'shareLinkList': ?shareLinkList,
    },
  };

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
    if (body.containsKey('code')) return _handleSsoCode(body);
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

  /// The one-time code of an app's single sign-on, proven with the PKCE
  /// verifier: used up by any attempt, valid or not.
  ResponseBody _handleSsoCode(Map<Object?, Object?> body) {
    final issued = _ssoCodes.remove(body['code']);
    final verifier = body['codeVerifier'] ?? body['code_verifier'];
    final challenge = verifier is String
        ? base64Url
              .encode(sha256.convert(ascii.encode(verifier)).bytes)
              .replaceAll('=', '')
        : null;
    if (issued == null || challenge != issued.challenge) {
      return _json(400, {
        'error': 'The sign-in code is invalid or expired',
        'code': 'invalid_code',
      });
    }
    final deviceName = body['deviceName'];
    return _issueAppKey(
      username: ssoUsername,
      deviceName: deviceName is String && deviceName.isNotEmpty
          ? deviceName
          : issued.deviceName,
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
}

class _PendingTwoFactor {
  _PendingTwoFactor({required this.username, required this.deviceName});

  final String username;
  final String deviceName;
  int failedAttempts = 0;
}

final _sessionRoutes = [
  _Route('DELETE', r'/api/auth/token', null, (fake, options, _) {
    final key = _presentedKey(options);
    if (key != null) fake.keys.remove(key);
    return _json(200, {'ok': true});
  }),
  _Route('GET', r'/api/users/(\d+)/avatar', 'read', (fake, options, m) {
    final account = fake.keys[_presentedKey(options)];
    if (account == null || !account.hasAvatar) {
      return _json(404, {'error': 'No profile picture'});
    }
    return ResponseBody.fromBytes(
      FakeInstance.avatarBytes,
      200,
      headers: {
        Headers.contentTypeHeader: ['image/png'],
      },
    );
  }),
  _Route('GET', r'/api/api-keys', 'admin', adminOnly: true, (f, o, _) {
    return _json(200, <Object?>[]);
  }),
];
