import 'instance_client.dart';
import 'instance_error.dart';
import 'library.dart';

/// What an API Key may do, found by side-effect-free scope probes.
class KeyScopes {
  const KeyScopes({
    required this.read,
    required this.write,
    required this.chat,
    required this.upload,
    required this.delete,
    this.metadata = false,
  });

  /// May read Documents (`read` scope).
  final bool read;

  /// May change Documents and restore them from Trash (`write` scope).
  final bool write;

  /// May use the AI chat (`chat` scope).
  final bool chat;

  /// May add Documents (`upload` scope).
  final bool upload;

  /// May delete Documents (`delete` scope).
  final bool delete;

  /// May create, edit and delete tags, correspondents and document types
  /// (`metadata` scope).
  final bool metadata;
}

/// Capability-detection requests (scope probes, Libraries) on top of an
/// [InstanceClient].
class ScopeProbe {
  const ScopeProbe(this._client);

  final InstanceClient _client;

  /// `GET /api/libraries`: the Libraries the key may read (Built-in
  /// Archive only; Companion Mode answers [ConflictError]). Part of
  /// Capability detection, so permission errors are not announced on
  /// [permissionErrors].
  Future<List<Library>> fetchLibraries() async {
    final json = await _client.getJson('/api/libraries', quiet: true);
    return [
      if (json is List)
        for (final item in json) ?Library.tryParse(item),
    ];
  }

  /// Probes the `read`, `write`, `chat`, `upload`, `delete` and `metadata`
  /// scopes, one after the other so a failure (429, network) keeps its
  /// [InstanceError] type.
  Future<KeyScopes> probeScopes() async => KeyScopes(
    read: await _probeRead(),
    write: await _probeWrite(),
    chat: await _probeChat(),
    upload: await _probeUpload(),
    delete: await _probeDelete(),
    metadata: await _probeMetadata(),
  );

  /// Checks the key may read Documents (`read` scope), without changing
  /// anything. Throws the Instance's [MissingScopeError] when it may not.
  Future<void> checkReadAccess() => _readOneDocument();

  /// Whether the key may read Documents (`read` scope).
  Future<bool> _probeRead() => _probe(() => _readOneDocument(quiet: true));

  Future<Object?> _readOneDocument({bool quiet = false}) => _client.getJson(
    '/api/documents',
    query: {'limit': '1', 'count': 'false'},
    quiet: quiet,
  );

  /// Whether the key may change Documents and restore them from Trash
  /// (`write` scope). Sends an empty bulk request that the Instance rejects
  /// before changing anything; falls back to `false` when the endpoint is
  /// unavailable on the Instance.
  Future<bool> _probeWrite() async {
    try {
      return await _probe(
        () => _client.postJson('/api/documents/bulk', const {}, quiet: true),
      );
    } on NotFoundError {
      return false;
    } on ConflictError {
      return false;
    }
  }

  /// Whether the key may use the AI chat (`chat` scope). Sends an empty
  /// search that the Instance rejects before running it.
  Future<bool> _probeChat() =>
      _probe(() => _client.postJson('/api/rag/search', const {}, quiet: true));

  /// Whether the key may add Documents (`upload` scope). Sends an empty
  /// JSON body that the Instance rejects before storing anything.
  Future<bool> _probeUpload() => _probe(
    () => _client.postJson('/api/documents/upload', const {}, quiet: true),
  );

  /// Whether the key may delete Documents (`delete` scope). Targets id `-1`,
  /// which the Instance rejects as invalid or not found only after checking
  /// the scope.
  Future<bool> _probeDelete() => _probe(() async {
    try {
      await _client.delete('/api/documents/-1', quiet: true);
    } on NotFoundError {
      // Not found is only answered after the scope check passed.
    }
  });

  /// Whether the key may manage tags, correspondents and document types
  /// (`metadata` scope). Sends an empty create request that the Instance
  /// rejects before creating anything; falls back to `false` when the endpoint
  /// is unavailable on the Instance.
  Future<bool> _probeMetadata() async {
    try {
      return await _probe(
        () => _client.postJson('/api/tags', const {}, quiet: true),
      );
    } on NotFoundError {
      return false;
    } on ConflictError {
      return false;
    }
  }

  /// Runs a side-effect-free scope probe: the Instance checks the scope
  /// before it validates the request, so a 400 (or success) means the key
  /// has the scope and [MissingScopeError] means it lacks it.
  Future<bool> _probe(Future<void> Function() request) async {
    try {
      await request();
      return true;
    } on BadRequestError {
      return true;
    } on MissingScopeError {
      return false;
    }
  }
}
