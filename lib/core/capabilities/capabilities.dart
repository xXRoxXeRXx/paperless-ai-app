import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../instance/instance_client.dart';
import '../instance/instance_error.dart';
import '../instance/session_info.dart';

/// Whether a function of the app can be used, and if not, why.
enum Access {
  available,

  /// The API Key lacks the permission (scope) for it.
  missingPermission,

  /// The Instance has the function switched off (chat without RAG).
  disabledOnInstance,

  /// Built-in Archive only: the key may upload, but there is no Library the
  /// user may add Documents to.
  noWritableLibrary;

  bool get isAvailable => this == Access.available;
}

/// The caller's role in a Library.
enum LibraryRole {
  viewer,
  editor,
  owner;

  static LibraryRole? tryParse(Object? value) => switch (value) {
    'viewer' => viewer,
    'editor' => editor,
    'owner' => owner,
    _ => null,
  };
}

/// A Library the API Key may read.
class Library {
  const Library({required this.id, required this.name, this.role});

  final int id;
  final String name;

  /// Null for an administrator who is not a member.
  final LibraryRole? role;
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
    this.libraries = const [],
    this.username,
  });

  /// Derives the Capabilities from what the Instance reported.
  ///
  /// [hasChatScope] and [hasUploadScope] come from scope probes;
  /// [libraries] from `GET /api/libraries` (empty without Libraries).
  factory Capabilities.derive({
    required SessionInfo session,
    required bool canRead,
    required bool hasChatScope,
    required bool hasUploadScope,
    required List<Library> libraries,
  }) {
    final archive = session.archive!;
    final isAdmin = session.user == null || session.user!.role == 'admin';
    bool writable(Library l) =>
        l.role == LibraryRole.editor ||
        l.role == LibraryRole.owner ||
        (l.role == null && isAdmin);

    final Access upload;
    if (!hasUploadScope) {
      upload = Access.missingPermission;
    } else if (archive.hasLibraries && !libraries.any(writable)) {
      upload = Access.noWritableLibrary;
    } else {
      upload = Access.available;
    }

    final documentChat = hasChatScope
        ? Access.available
        : Access.missingPermission;
    return Capabilities(
      archiveMode: archive.mode,
      instanceVersion: session.version,
      username: session.user?.username,
      canRead: canRead,
      archiveChat: session.ragEnabled
          ? documentChat
          : Access.disabledOnInstance,
      documentChat: documentChat,
      upload: upload,
      hasLibraries: archive.hasLibraries,
      libraries: archive.hasLibraries ? libraries : const [],
    );
  }

  final ArchiveMode archiveMode;

  /// Paperless-AI version of the Instance, for example `4.5.2`.
  final String instanceVersion;

  /// The user behind the API Key. Null for the pre-4.5 global key.
  final String? username;

  /// The key may read Documents (`read` scope).
  final bool canRead;

  /// Archive Chat needs the `chat` scope and chat switched on.
  final Access archiveChat;

  /// Document Chat needs only the `chat` scope.
  final Access documentChat;

  /// Adding Documents.
  final Access upload;

  /// The Instance has Libraries (Built-in Archive). Library controls appear
  /// only when this is true.
  final bool hasLibraries;

  /// The Libraries the key may read.
  final List<Library> libraries;
}

/// Detects the [Capabilities] of the current connection.
///
/// Null while disconnected. Detection runs on app start, after every
/// connect, after [recheck], and whenever a request of the Instance client
/// fails with a missing permission or a forbidden error.
class CapabilitiesController extends AsyncNotifier<Capabilities?> {
  @override
  Future<Capabilities?> build() async {
    // Waits for the stored credentials on app start.
    await ref.watch(connectionControllerProvider.future);
    final client = ref.watch(instanceClientProvider);
    if (client == null) return null;

    final permissionErrors = client.permissionErrors.listen(
      (_) => ref.invalidateSelf(),
    );
    ref.onDispose(permissionErrors.cancel);

    return _detect(client);
  }

  /// Detects the Capabilities again, for example after the user changed the
  /// key's permissions on the Instance.
  Future<void> recheck() async {
    ref.invalidateSelf();
    await future;
  }

  static Future<Capabilities> _detect(InstanceClient client) async {
    final session = await client.fetchSession();
    if (!session.authenticated) throw const UnauthorizedError();
    if (session.setupRequired || session.archive == null) {
      throw const InstanceNotSetUpError();
    }

    // One after the other, so a failure keeps its InstanceError type.
    final canRead = await client.probeRead();
    final hasChatScope = await client.probeChat();
    final hasUploadScope = await client.probeUpload();

    final libraries = session.archive!.hasLibraries && canRead
        ? _parseLibraries(await client.getJson('/api/libraries', quiet: true))
        : const <Library>[];

    return Capabilities.derive(
      session: session,
      canRead: canRead,
      hasChatScope: hasChatScope,
      hasUploadScope: hasUploadScope,
      libraries: libraries,
    );
  }

  static List<Library> _parseLibraries(Object? json) => [
    if (json is List)
      for (final item in json)
        if (item is Map && item['id'] is int && item['name'] is String)
          Library(
            id: item['id'] as int,
            name: item['name'] as String,
            role: LibraryRole.tryParse(item['role']),
          ),
  ];
}

/// The [Capabilities] of the current connection, app-wide.
final capabilitiesProvider =
    AsyncNotifierProvider<CapabilitiesController, Capabilities?>(
      CapabilitiesController.new,
      // Failures are shown with a "check again" action instead.
      retry: (_, _) => null,
    );
