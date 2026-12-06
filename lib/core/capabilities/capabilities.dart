import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../instance/instance_auth.dart';
import '../instance/instance_client.dart';
import '../instance/instance_version.dart';
import '../instance/library.dart';
import '../instance/scope_probe.dart';
import '../instance/session_info.dart';

export '../instance/library.dart' show Library, LibraryRole;

/// Whether a function of the app can be used, and if not, why.
enum Access {
  available,

  /// The API Key lacks the permission (scope) for it.
  missingPermission,

  /// The Instance has the function switched off (chat without RAG, no
  /// date recognition).
  disabledOnInstance,

  /// Built-in Archive only: the key may upload, but there is no Library the
  /// user may add Documents to.
  noWritableLibrary;

  bool get isAvailable => this == Access.available;
}

/// What the connected Instance allows the app to do: derived from its
/// archive mode and the permissions (scopes) of the API Key.
///
/// Read it through [capabilitiesProvider]; never decide from the archive
/// mode or a scope directly.
class Capabilities {
  const Capabilities({
    required this.archiveMode,
    required this.instanceVersion,
    required this.canRead,
    required this.archiveChat,
    required this.documentChat,
    required this.upload,
    required this.hasLibraries,
    this.canWrite = false,
    this.canDelete = false,
    this.canManageMetadata = false,
    this.shareLinksAvailable = false,
    this.shareLinkListAvailable = false,
    this.calendar = Access.disabledOnInstance,
    this.trash = Access.disabledOnInstance,
    this.libraries = const [],
    this.uploadLibraries = const [],
    this.ownerLibraries = const [],
    this.username,
    this.displayName,
    this.avatarUrl,
    this.userRole,
  });

  /// Derives the Capabilities from what the Instance reported.
  ///
  /// [scopes] come from scope probes; [libraries] from `GET /api/libraries`
  /// (empty without Libraries).
  factory Capabilities.derive({
    required SessionInfo session,
    required KeyScopes scopes,
    required List<Library> libraries,
  }) {
    final archive = session.archive!;
    final isAdmin =
        session.user == null || session.user!.role == UserRole.admin;
    bool writable(Library l) =>
        l.role == LibraryRole.editor ||
        l.role == LibraryRole.owner ||
        (l.role == null && isAdmin);
    bool owned(Library l) =>
        l.role == LibraryRole.owner || (l.role == null && isAdmin);

    final Access upload;
    if (!scopes.upload) {
      upload = Access.missingPermission;
    } else if (archive.hasLibraries && !libraries.any(writable)) {
      upload = Access.noWritableLibrary;
    } else {
      upload = Access.available;
    }

    final documentChat = scopes.chat
        ? Access.available
        : Access.missingPermission;
    final trash = !archive.hasTrash
        ? Access.disabledOnInstance
        : scopes.read
        ? Access.available
        : Access.missingPermission;
    return Capabilities(
      archiveMode: archive.mode,
      instanceVersion: session.version,
      username: session.user?.username,
      displayName: session.user?.displayName,
      avatarUrl: session.user?.avatarUrl,
      userRole: session.user?.role,
      canRead: scopes.read,
      canWrite: scopes.write,
      canDelete: scopes.delete,
      canManageMetadata: archive.canManageMetadata && scopes.metadata,
      shareLinksAvailable:
          archive.mode == ArchiveMode.builtIn &&
          archive.shareLinks &&
          scopes.read &&
          scopes.write,
      shareLinkListAvailable: archive.shareLinkList,
      archiveChat: session.ragEnabled
          ? documentChat
          : Access.disabledOnInstance,
      documentChat: documentChat,
      upload: upload,
      calendar: !scopes.read
          ? Access.missingPermission
          : session.calendarEnabled
          ? Access.available
          : Access.disabledOnInstance,
      trash: trash,
      hasLibraries: archive.hasLibraries,
      libraries: archive.hasLibraries ? libraries : const [],
      uploadLibraries: archive.hasLibraries
          ? libraries.where(writable).toList()
          : const [],
      ownerLibraries: archive.hasLibraries
          ? libraries.where(owned).toList()
          : const [],
    );
  }

  final ArchiveMode archiveMode;

  /// Paperless-AI version of the Instance, for example `4.5.2`.
  final String instanceVersion;

  /// The user behind the API Key. Null for the pre-4.5 global key.
  final String? username;

  /// The user's display name; null when none is set or the Instance is
  /// older than 4.8.
  final String? displayName;

  /// Validated relative path of the user's profile picture on the Instance;
  /// null when there is none, the URL is invalid, or the Instance is older
  /// than 4.8.
  final AvatarPath? avatarUrl;

  /// The user's role on the Instance; null when unknown or for a global key.
  final UserRole? userRole;

  /// How to address the user: the display name, or else the username.
  String? get userName => displayName ?? username;

  /// The key may read Documents (`read` scope).
  final bool canRead;

  /// The key may change Documents and restore them from Trash (`write` scope).
  final bool canWrite;

  /// The key may delete Documents (`delete` scope).
  final bool canDelete;

  /// The Instance supports managing metadata and the key has the `metadata`
  /// scope. Use [canManageMetadataItem] to also check Library write access.
  final bool canManageMetadata;

  /// The Instance offers Share Links (Built-in Archive, switched on) and the
  /// key has the `read` and `write` scopes. Use [canShareLinks] to also
  /// check Library write access.
  final bool shareLinksAvailable;

  /// The Instance offers `GET /api/share-links` (Paperless-AI 4.9.0+).
  /// Use [shareLinksOverview] to check all prerequisites including Library
  /// write access.
  final bool shareLinkListAvailable;

  /// Whether the user may list, create and revoke the Share Links of a
  /// Document belonging to [libraryId]. Needs [shareLinksAvailable]; with Libraries,
  /// the user must also have write access (`editor`, `owner`, or admin) to
  /// that Library.
  bool canShareLinks({int? libraryId}) =>
      shareLinksAvailable && _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the app-wide Share links overview is available: needs
  /// [shareLinkListAvailable] and everything [canShareLinks] needs (Built-in
  /// Archive, `archive.shareLinks`, `read` + `write` scopes, and at least one
  /// writable Library when Libraries are enabled).
  bool get shareLinksOverview => shareLinkListAvailable && canShareLinks();

  /// Whether the user may create, rename or delete a tag, correspondent or
  /// document type belonging to [libraryId]. Needs [canManageMetadata]; in
  /// the Built-in Archive with Libraries, the user must also have write access
  /// (`editor`, `owner`, or admin) to that Library (or at least one Library
  /// when [libraryId] is null).
  bool canManageMetadataItem({int? libraryId}) =>
      canManageMetadata && _hasLibraryAccess(uploadLibraries, libraryId);

  /// The Processing Status of an uploaded Document can be followed: the
  /// Built-in Archive returns the stored Document and the key may read it.
  /// Companion Mode returns no Document to follow.
  bool get canTrackProcessing => archiveMode == ArchiveMode.builtIn && canRead;

  /// Whether the Instance supports bulk ZIP downloads (`GET /api/documents/download`,
  /// Paperless-AI 4.8.1+) and the API Key may read Documents.
  bool get canDownloadZip =>
      canRead && isVersionAtLeast(instanceVersion, bulkDownloadMinimumVersion);

  /// Whether the Instance supports Document Notes (Built-in Archive,
  /// Paperless-AI 4.8.1+) and the API Key may read Documents.
  bool get canReadNotes =>
      archiveMode == ArchiveMode.builtIn &&
      canRead &&
      isVersionAtLeast(instanceVersion, notesMinimumVersion);

  /// Whether the user may add a note to a Document belonging to [libraryId].
  /// Needs [canReadNotes], the `write` scope, and (with Libraries) write access
  /// (`editor`, `owner`, or admin) to that Library.
  bool canAddNote({int? libraryId}) =>
      canReadNotes && canWrite && _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the user may delete a note for which the Instance reported
  /// [noteCanDelete]. Needs [canReadNotes], the `write` scope, and
  /// [noteCanDelete].
  bool canDeleteNote({required bool noteCanDelete}) =>
      canReadNotes && canWrite && noteCanDelete;

  /// Whether the user may change the metadata of a Document belonging to
  /// [libraryId] (title, date, correspondent, document type, tags,
  /// Library). Needs the `write` scope; in the Built-in Archive with
  /// Libraries, the user must also have write access (`editor`, `owner`,
  /// or admin) to that Library (or at least one Library when [libraryId]
  /// is null).
  bool canEditDocument({int? libraryId}) =>
      canWrite && _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the user may delete a Document belonging to [libraryId].
  /// Needs the `delete` scope; in the Built-in Archive with Libraries,
  /// the user must also have write access (`editor`, `owner`, or admin)
  /// to that Library.
  bool canDeleteDocument({int? libraryId}) =>
      canDelete && _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the user may restore a trashed Document belonging to [libraryId].
  /// Needs native Trash, the `write` scope, and (with Libraries) write access
  /// (`editor`, `owner`, or admin) to that Library.
  bool canRestoreDocument({int? libraryId}) =>
      trash.isAvailable &&
      canWrite &&
      _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the user may permanently delete a trashed Document belonging to
  /// [libraryId]. Needs native Trash, the `delete` scope, and (with Libraries)
  /// owner access (`owner`, or admin) to that Library.
  bool canPurgeDocument({int? libraryId}) =>
      trash.isAvailable &&
      canDelete &&
      _hasLibraryAccess(ownerLibraries, libraryId);

  bool _hasLibraryAccess(List<Library> allowed, int? libraryId) {
    if (!hasLibraries) return true;
    if (libraryId == null) return allowed.isNotEmpty;
    return allowed.any((l) => l.id == libraryId);
  }

  /// Archive Chat needs the `chat` scope and chat switched on.
  final Access archiveChat;

  /// Document Chat needs only the `chat` scope.
  final Access documentChat;

  /// Adding Documents.
  final Access upload;

  /// The Calendar: needs the `read` scope and date recognition switched on.
  final Access calendar;

  /// The Trash: needs native Trash (Built-in Archive) and the `read` scope.
  final Access trash;

  /// The Instance has Libraries (Built-in Archive). Library controls appear
  /// only when this is true.
  final bool hasLibraries;

  /// The Libraries the key may read.
  final List<Library> libraries;

  /// The [libraries] the user may add Documents to.
  final List<Library> uploadLibraries;

  /// The [libraries] the user owns (may permanently delete trashed Documents).
  final List<Library> ownerLibraries;
}

/// Detects the [Capabilities] of the current connection.
///
/// Null while disconnected. Detection runs on app start, after every
/// connect, after [recheck], and whenever a request of the Instance client
/// fails with a missing permission or a forbidden error.
class CapabilitiesController extends AsyncNotifier<Capabilities?> {
  @override
  Future<Capabilities?> build() async {
    // Waits for the stored credentials on app start. Only the active
    // Account and its client matter: a remembered user is no reason to
    // detect again.
    final accountId = await ref.watch(
      connectionControllerProvider.selectAsync(
        (status) => status is Connected ? status.account.id : null,
      ),
    );
    final client = ref.watch(instanceClientProvider);
    if (client == null || accountId == null) return null;

    final permissionErrors = client.permissionErrors.listen(
      (_) => ref.invalidateSelf(),
    );
    ref.onDispose(permissionErrors.cancel);

    final (capabilities, user) = await _detect(client);
    await ref
        .read(connectionControllerProvider.notifier)
        .rememberUser(accountId, user);
    return capabilities;
  }

  /// Detects the Capabilities again, for example after the user changed the
  /// key's permissions on the Instance.
  Future<void> recheck() async {
    ref.invalidateSelf();
    await future;
  }

  /// The Capabilities, and the user the Instance reported for the key.
  static Future<(Capabilities, SessionUser?)> _detect(
    InstanceClient client,
  ) async {
    final probe = ScopeProbe(client);
    final session = await InstanceAuth(client).fetchUsableSession();
    final scopes = await probe.probeScopes();

    final libraries = session.archive!.hasLibraries && scopes.read
        ? await probe.fetchLibraries()
        : const <Library>[];

    final capabilities = Capabilities.derive(
      session: session,
      scopes: scopes,
      libraries: libraries,
    );
    return (capabilities, session.user);
  }
}

/// Reads [capabilitiesProvider] past the Capabilities it still holds of
/// the previous connection, such as the Account switched from, while
/// detection runs again and after it failed.
extension CurrentCapabilities on AsyncValue<Capabilities?> {
  /// The Capabilities of the current connection. Null while disconnected,
  /// while detecting for a new connection and after detection failed.
  ///
  /// While detection runs again on the same connection ([recheck], or a
  /// permission error), the Capabilities detected before still belong to
  /// it and stay, so screens do not fall back to "checking" meanwhile.
  ///
  /// [recheck]: CapabilitiesController.recheck
  Capabilities? get current =>
      hasError || (isLoading && !isRefreshing) ? null : value;

  /// Detection failed and is not running again.
  bool get detectionFailed => hasError && !isLoading;

  /// Detection is running (again).
  bool get detecting => isLoading;
}

/// The [Capabilities] of the current connection, app-wide. Read them with
/// [CurrentCapabilities.current].
final capabilitiesProvider =
    AsyncNotifierProvider<CapabilitiesController, Capabilities?>(
      CapabilitiesController.new,
      // Failures are shown with a "check again" action instead.
      retry: (_, _) => null,
    );
