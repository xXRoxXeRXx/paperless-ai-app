import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../../../documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import '../metadata_repository.dart';

/// [MetadataRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient]: name, and colour for tags. Matching rules, inbox
/// tags, the tag hierarchy and permissions are left as they are.
class PaperlessNgxMetadataRepository implements MetadataRepository {
  const PaperlessNgxMetadataRepository(this._client);

  final PaperlessNgxClient _client;

  /// The list path of [kind].
  static String _path(MetadataKind kind) => switch (kind) {
    MetadataKind.tags => '/api/tags/',
    MetadataKind.correspondents => '/api/correspondents/',
    MetadataKind.documentTypes => '/api/document_types/',
  };

  /// Every page of the list of [kind].
  @override
  Future<List<MetadataItem>> fetch(MetadataKind kind) => _client.getAllPages(
    _path(kind),
    parseItem: parsePaperlessNgxMetadataItem,
  );

  /// `POST` to the list of [kind] with Auto matching
  /// (`matching_algorithm: 6`), the Paperless-ngx web app's default.
  /// Paperless-ngx has no Libraries: [libraryId] is ignored.
  @override
  Future<MetadataItem> create(
    MetadataKind kind, {
    required String name,
    int? libraryId,
    String? colorHex,
  }) async {
    final json = await _unique(
      () => _client.postJson(_path(kind), {
        'name': name.trim(),
        'matching_algorithm': autoMatchingAlgorithm,
        if (kind.hasColor && colorHex != null) 'color': colorHex,
      }),
    );
    final item = parsePaperlessNgxMetadataItem(json);
    if (item == null) throw const NotPaperlessAiError();
    return item;
  }

  /// Paperless-ngx's `matching_algorithm` for Auto.
  static const autoMatchingAlgorithm = 6;

  /// `PATCH` the item's name and, for a tag, its colour. Paperless-ngx
  /// always has a tag colour, so clearing it is not sent.
  @override
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) async {
    await _unique(
      () => _client.patchJson('${_path(kind)}$id/', {
        'name': name.trim(),
        if (kind.hasColor && colorHex != null && !clearColor) 'color': colorHex,
      }),
    );
  }

  /// `DELETE` the item (204). On Paperless-ngx 3.x deleting a tag deletes
  /// its child tags too (see [MetadataItem.childCount]).
  @override
  Future<void> delete(MetadataKind kind, int id) =>
      _client.delete('${_path(kind)}$id/');

  /// Runs [request], turning Paperless-ngx's refusal of a name that exists
  /// already (400, "Object violates owner / name unique constraint") into
  /// [NameAlreadyExistsError].
  static Future<Object?> _unique(Future<Object?> Function() request) async {
    try {
      return await request();
    } on BadRequestError catch (e) {
      final message = e.message?.toLowerCase() ?? '';
      if (e.statusCode == 400 &&
          (message.contains('unique') || message.contains('already exists'))) {
        throw const NameAlreadyExistsError();
      }
      rethrow;
    }
  }
}
