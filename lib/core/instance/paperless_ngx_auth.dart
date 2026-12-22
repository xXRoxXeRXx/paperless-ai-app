import 'instance_error.dart';
import 'paperless_ngx_client.dart';
import 'session_info.dart';

/// Detection and sign-in workflows of a Paperless-ngx Instance on top of a
/// [PaperlessNgxClient]. The Paperless-AI counterpart is `InstanceAuth`.
class PaperlessNgxAuth {
  const PaperlessNgxAuth(this._client);

  final PaperlessNgxClient _client;

  /// Whether the client's URL is a Paperless-ngx Instance, asked without
  /// signing in: `GET /api/token/` answers 405 with a DRF body there, and
  /// nothing else does.
  ///
  /// Throws [UnsupportedPaperlessNgxVersionError] when it is Paperless-ngx
  /// but does not offer the API version the app speaks (older than
  /// 2.16.0): DRF checks the version before the method.
  Future<bool> isPaperlessNgx() async {
    try {
      await _client.getJson('/api/token/', quiet: true);
      return false;
    } on BadRequestError catch (e) {
      // The DRF body is what tells Django REST framework apart from any
      // other server that refuses a GET.
      return e.statusCode == 405 && e.message != null;
    } on UnsupportedPaperlessNgxVersionError {
      rethrow;
    } on InstanceError {
      return false;
    }
  }

  /// `POST /api/token/`: exchanges [username] and [password] (and, for a
  /// user with two-factor sign-in, the TOTP [code]) for the user's API
  /// Token. Returns null when the Instance asks for a code that was not
  /// given.
  ///
  /// Throws [InvalidCredentialsError] for a wrong username or password and
  /// [InvalidTwoFactorCodeError] for a wrong code. Paperless-ngx answers
  /// all of them with 400 and tells them apart only in the message.
  Future<String?> obtainToken({
    required String username,
    required String password,
    String? code,
  }) async {
    final Object? json;
    try {
      json = await _client.postJson('/api/token/', {
        'username': username,
        'password': password,
        'code': ?code,
      }, quiet: true);
    } on BadRequestError catch (e) {
      if (e.statusCode != 400) rethrow;
      if (_isAboutTwoFactorCode(e.message)) {
        if (code == null) return null;
        throw const InvalidTwoFactorCodeError();
      }
      throw const InvalidCredentialsError();
    }
    final token = json is Map ? json['token'] : null;
    if (token is! String || token.isEmpty) throw const NotPaperlessAiError();
    return token;
  }

  /// Whether a rejected token request is about the two-factor code
  /// ("MFA code is required", "Invalid MFA code") rather than username and
  /// password ("Unable to log in with provided credentials."). Only "MFA"
  /// counts: a refusal that merely mentions a code, such as from a proxy,
  /// is about the credentials.
  static bool _isAboutTwoFactorCode(String? message) =>
      message?.toLowerCase().contains('mfa') ?? false;

  /// `GET /api/ui_settings/`: the user behind the client's API Token.
  /// Throws [UnauthorizedError] when the token is not accepted, and
  /// [NotPaperlessAiError] when the answer names no user.
  Future<SessionUser> fetchUser({bool quiet = false}) async =>
      (await fetchProfile(quiet: quiet)).user;

  /// `GET /api/ui_settings/`: the user behind the client's API Token with
  /// their permissions, and the release the Instance runs. Parsed
  /// defensively: anything but a list of strings counts as no permission.
  /// Throws as [fetchUser] does. [quiet] and [announcePermissionErrors] are
  /// those of [PaperlessNgxClient.getJson].
  Future<PaperlessNgxProfile> fetchProfile({
    bool quiet = false,
    bool announcePermissionErrors = true,
  }) async {
    final json = await _client.getJson(
      '/api/ui_settings/',
      quiet: quiet,
      announcePermissionErrors: announcePermissionErrors,
    );
    final user = json is Map ? json['user'] : null;
    final username = user is Map ? user['username'] : null;
    if (username is! String || username.isEmpty) {
      throw const NotPaperlessAiError();
    }
    String part(String key) => switch (user[key]) {
      final String s => s.trim(),
      _ => '',
    };
    final displayName = '${part('first_name')} ${part('last_name')}'.trim();
    final isSuperuser = user['is_superuser'] == true;
    final permissions = (json as Map)['permissions'];
    final settings = json['settings'];
    return PaperlessNgxProfile(
      user: SessionUser(
        username: username,
        displayName: displayName.isEmpty ? null : displayName,
        role: isSuperuser ? UserRole.admin : UserRole.member,
      ),
      isSuperuser: isSuperuser,
      permissions: {
        if (permissions is List)
          for (final p in permissions)
            if (p is String) _codename(p),
      },
      version: _client.instanceVersion,
      notesEnabled: settings is! Map || settings['notes_enabled'] != false,
      aiEnabled: settings is Map && settings['ai_enabled'] == true,
      trashDelayDays: switch (settings is Map
          ? settings['trash_delay']
          : null) {
        final int days when days >= 0 => days,
        _ => PaperlessNgxProfile.defaultTrashDelayDays,
      },
    );
  }
}

/// A Django permission without its app label: Paperless-ngx's
/// `GET /api/ui_settings/` sends bare codenames such as `add_document`,
/// so the app compares those; a label sent anyway is dropped.
String _codename(String permission) =>
    permission.substring(permission.indexOf('.') + 1);

/// `view_document`: may read Documents.
const ngxViewDocumentPermission = 'view_document';

/// `add_document`: may add Documents.
const ngxAddDocumentPermission = 'add_document';

/// `change_document`: may edit Documents (where the Document's
/// own permissions allow it, too).
const ngxChangeDocumentPermission = 'change_document';

/// `delete_document`: may delete Documents.
const ngxDeleteDocumentPermission = 'delete_document';

/// `view_paperlesstask`: may read tasks, such as the one
/// consuming an upload.
const ngxViewTaskPermission = 'view_paperlesstask';

/// `view_savedview`: may read the Saved Views.
const ngxViewSavedViewPermission = 'view_savedview';
const ngxAddSavedViewPermission = 'add_savedview';
const ngxChangeSavedViewPermission = 'change_savedview';
const ngxDeleteSavedViewPermission = 'delete_savedview';

/// `view_sharelink`, `add_sharelink`,
/// `delete_sharelink`: may list, create and revoke Share Links.
const ngxViewShareLinkPermission = 'view_sharelink';
const ngxAddShareLinkPermission = 'add_sharelink';
const ngxDeleteShareLinkPermission = 'delete_sharelink';

/// `view_note`, `add_note`, `delete_note`:
/// may read, add and delete Document Notes.
const ngxViewNotePermission = 'view_note';
const ngxAddNotePermission = 'add_note';
const ngxDeleteNotePermission = 'delete_note';

/// What `GET /api/ui_settings/` tells about the user behind an API Token.
class PaperlessNgxProfile {
  const PaperlessNgxProfile({
    required this.user,
    this.isSuperuser = false,
    this.permissions = const {},
    this.version,
    this.notesEnabled = true,
    this.aiEnabled = false,
    this.trashDelayDays = defaultTrashDelayDays,
  });

  /// Paperless-ngx's default `EMPTY_TRASH_DELAY`.
  static const defaultTrashDelayDays = 30;

  /// After how many days the Instance empties a Document from its trash
  /// (`settings.trash_delay`).
  final int trashDelayDays;

  final SessionUser user;

  /// The user's `notes_enabled` UI setting: whether Document Notes are
  /// switched on. On when the Instance does not say.
  final bool notesEnabled;

  /// Whether the Instance has its AI features (chat, AI suggestions)
  /// switched on (`settings.ai_enabled`, Paperless-ngx 3.x). Off when the
  /// Instance does not say, as releases without AI.
  final bool aiEnabled;

  /// A superuser has every permission, listed or not.
  final bool isSuperuser;

  /// Django permission codenames, without their app label, such as
  /// [ngxViewDocumentPermission].
  final Set<String> permissions;

  /// The Paperless-ngx release from the `X-Version` header; null when the
  /// Instance did not send it.
  final String? version;
}
