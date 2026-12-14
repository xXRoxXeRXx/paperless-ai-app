/// Archive mode of an Instance.
enum ArchiveMode {
  /// The Instance stores the Documents itself (`builtin`).
  builtIn,

  /// The Documents live in Paperless-ngx (`paperless`).
  companion,
}

/// What `GET /api/session` says about the archive.
class ArchiveInfo {
  const ArchiveInfo({
    required this.mode,
    required this.hasLibraries,
    this.hasTrash = false,
    this.deletesToTrash = false,
    this.canManageMetadata = true,
    this.shareLinks = false,
    this.shareLinkList = false,
  });

  final ArchiveMode mode;

  /// `archive.capabilities.libraries`: true only for the Built-in Archive.
  final bool hasLibraries;

  /// `archive.capabilities.trash == 'native'`: true only when the Instance
  /// manages its own Trash (Built-in Archive).
  final bool hasTrash;

  /// `archive.capabilities.trash` is `native` or `external`: deleting a
  /// Document moves it to a Trash where it can be restored, the Instance's
  /// own or, in Companion Mode, that of the Paperless-ngx behind it.
  final bool deletesToTrash;

  /// `archive.capabilities.manageMetadata`: whether the Instance supports
  /// creating, editing and deleting tags, correspondents and document types.
  final bool canManageMetadata;

  /// `archive.shareLinks`: the Instance lets Documents be shared through
  /// public Share Links (Built-in Archive, Paperless-AI 4.8.1+, switched on
  /// in its settings). Absent on older Instances, so false there.
  final bool shareLinks;

  /// `archive.shareLinkList`: the Instance offers `GET /api/share-links` to
  /// list Share Links across all Documents (Built-in Archive, Paperless-AI
  /// 4.9.0+). Absent on older Instances, so false there.
  final bool shareLinkList;
}

/// A user's role on the Instance.
enum UserRole {
  admin,
  member;

  static UserRole? tryParse(Object? value) => switch (value) {
    'admin' => admin,
    'member' => member,
    _ => null,
  };
}

/// A validated relative avatar path under `/api/users/` on the Instance.
///
/// Guaranteed to have no scheme, authority, or path-traversal segments, and
/// decodable query parameters.
class AvatarPath {
  const AvatarPath._(this.path, this.queryParameters);

  /// Parses [raw] as a relative avatar path under `/api/users/`. Returns null
  /// if malformed or outside `/api/users/`.
  static AvatarPath? tryParse(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    if (!uri.path.startsWith('/api/users/')) return null;
    if (uri.path.contains('..') || uri.path.contains(r'\')) return null;
    final Map<String, String> query;
    try {
      for (final segment in uri.pathSegments) {
        if (segment.contains('..') ||
            segment.contains('/') ||
            segment.contains(r'\')) {
          return null;
        }
      }
      query = uri.queryParameters;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
    return AvatarPath._(uri.path, query);
  }

  /// Relative path on the Instance, for example `/api/users/2/avatar`.
  final String path;

  /// Decoded query parameters, for example `{'v': '0123456789ab'}`.
  final Map<String, String> queryParameters;
}

/// The user behind the API Key. Absent when unauthenticated or when using a
/// legacy global key.
class SessionUser {
  const SessionUser({
    required this.username,
    this.displayName,
    this.avatarUrl,
    this.role,
  });

  final String username;

  /// The name the user chose to be shown by; null when none is set.
  final String? displayName;

  /// Validated relative path of the user's profile picture on the Instance,
  /// such as `/api/users/2/avatar?v=0123456789ab`; null when the user has
  /// none or the URL is invalid.
  final AvatarPath? avatarUrl;

  /// Null when the Instance did not report a known role.
  final UserRole? role;
}

/// Parsed answer of `GET /api/session`, the Instance's discovery endpoint.
class SessionInfo {
  const SessionInfo({
    required this.version,
    required this.authenticated,
    required this.setupRequired,
    required this.ragEnabled,
    this.calendarEnabled = false,
    this.archive,
    this.user,
    this.appSso = false,
    this.ssoLabel,
  });

  /// Returns null when [json] does not look like a Paperless-AI 4.x session.
  static SessionInfo? tryParse(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    if (version is! String) return null;

    final archiveJson = json['archive'];
    ArchiveInfo? archive;
    if (archiveJson is Map) {
      final mode = switch (archiveJson['mode']) {
        'builtin' => ArchiveMode.builtIn,
        'paperless' => ArchiveMode.companion,
        _ => null,
      };
      final capabilities = archiveJson['capabilities'];
      if (mode != null) {
        archive = ArchiveInfo(
          mode: mode,
          hasLibraries:
              capabilities is Map && capabilities['libraries'] == true,
          hasTrash: capabilities is Map && capabilities['trash'] == 'native',
          deletesToTrash:
              capabilities is Map &&
              (capabilities['trash'] == 'native' ||
                  capabilities['trash'] == 'external'),
          canManageMetadata:
              capabilities is! Map || capabilities['manageMetadata'] != false,
          shareLinks: archiveJson['shareLinks'] == true,
          shareLinkList: archiveJson['shareLinkList'] == true,
        );
      }
    }

    final userJson = json['user'];
    final features = json['features'];
    final login = json['login'];
    return SessionInfo(
      appSso: login is Map && login['appSso'] == true,
      ssoLabel: switch (login is Map ? login['sso'] : null) {
        final String label when label.trim().isNotEmpty => label.trim(),
        _ => null,
      },
      version: version,
      authenticated: json['authenticated'] == true,
      setupRequired: json['setupRequired'] == true,
      ragEnabled: features is Map && features['rag'] == true,
      calendarEnabled: features is Map && features['calendar'] == true,
      archive: archive,
      user: userJson is Map && userJson['username'] is String
          ? SessionUser(
              username: userJson['username'] as String,
              displayName: switch (userJson['displayName']) {
                final String name when name.trim().isNotEmpty => name.trim(),
                _ => null,
              },
              avatarUrl: switch (userJson['avatarUrl']) {
                final String url => AvatarPath.tryParse(url),
                _ => null,
              },
              role: UserRole.tryParse(userJson['role']),
            )
          : null,
    );
  }

  /// Paperless-AI version, for example `4.8.0`.
  final String version;

  /// Whether the API Key sent with the request was accepted.
  final bool authenticated;

  final bool setupRequired;

  /// `features.rag`: Archive Chat is switched on.
  final bool ragEnabled;

  /// `features.calendar`: the Instance looks for dates (appointments, due
  /// dates, deadlines) in Documents.
  final bool calendarEnabled;

  /// Null while the archive is not configured.
  final ArchiveInfo? archive;

  final SessionUser? user;

  /// `login.appSso` (Paperless-AI 4.10+): apps may sign in with single
  /// sign-on, because an admin allowed an app address.
  final bool appSso;

  /// `login.sso`: the label of the single sign-on button the admin chose,
  /// such as `Sign in with Keycloak`; null without single sign-on.
  final String? ssoLabel;
}
