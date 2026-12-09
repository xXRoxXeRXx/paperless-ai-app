import '../../../../core/instance/instance_error.dart';
import '../../../../core/instance/paperless_ngx_client.dart';
import '../../../documents/data/paperless_ngx/paperless_ngx_documents_json.dart';
import '../metadata_repository.dart';

/// [MetadataRepository] of a Paperless-ngx Instance, through
/// [PaperlessNgxClient]. Renaming and deleting are not offered on
/// Paperless-ngx yet (see the Capabilities) and throw [UnsupportedError];
/// creating serves editing a Document with a name the Instance does not
/// know.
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
    final json = await _client.postJson(_path(kind), {
      'name': name.trim(),
      'matching_algorithm': autoMatchingAlgorithm,
      if (kind.hasColor && colorHex != null) 'color': colorHex,
    });
    final item = parsePaperlessNgxMetadataItem(json);
    if (item == null) throw const NotPaperlessAiError();
    return item;
  }

  /// Paperless-ngx's `matching_algorithm` for Auto.
  static const autoMatchingAlgorithm = 6;

  @override
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) => throw UnsupportedError('Managing metadata on Paperless-ngx');

  @override
  Future<void> delete(MetadataKind kind, int id) =>
      throw UnsupportedError('Managing metadata on Paperless-ngx');
}
