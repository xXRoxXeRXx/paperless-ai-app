import '../../../../core/instance/instance_client.dart';
import '../../../../core/instance/instance_error.dart';
import '../../../documents/data/paperless_ai/paperless_ai_documents_json.dart';
import '../metadata_repository.dart';

/// [MetadataRepository] of a Paperless-AI Instance, through
/// [InstanceClient].
class PaperlessAiMetadataRepository implements MetadataRepository {
  const PaperlessAiMetadataRepository(this._client);

  final InstanceClient _client;

  /// The path segment of [kind] under `/api/`.
  static String _path(MetadataKind kind) => switch (kind) {
    MetadataKind.tags => 'tags',
    MetadataKind.correspondents => 'correspondents',
    MetadataKind.documentTypes => 'document-types',
  };

  /// `GET /api/{kind}`.
  @override
  Future<List<MetadataItem>> fetch(MetadataKind kind) async {
    final json = await _client.getJson('/api/${_path(kind)}');
    if (json is! List) throw const NotPaperlessAiError();
    return [for (final item in json) ?parsePaperlessAiMetadataItem(item)];
  }

  /// `POST /api/{kind}`.
  @override
  Future<MetadataItem> create(
    MetadataKind kind, {
    required String name,
    int? libraryId,
    String? colorHex,
  }) async {
    final json = await _client.postJson('/api/${_path(kind)}', {
      'name': name.trim(),
      'libraryId': ?libraryId,
      if (kind.hasColor && colorHex != null) 'color': colorHex,
    });
    final item = parsePaperlessAiMetadataItem(json);
    if (item == null) throw const NotPaperlessAiError();
    return item;
  }

  /// `PATCH /api/{kind}/{id}`.
  @override
  Future<void> update(
    MetadataKind kind,
    int id, {
    required String name,
    String? colorHex,
    bool clearColor = false,
  }) async {
    await _client.patchJson('/api/${_path(kind)}/$id', {
      'name': name.trim(),
      if (kind.hasColor && (colorHex != null || clearColor))
        'color': clearColor ? null : colorHex,
    });
  }

  /// `DELETE /api/{kind}/{id}`.
  @override
  Future<void> delete(MetadataKind kind, int id) =>
      _client.delete('/api/${_path(kind)}/$id');
}
