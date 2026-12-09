import '../../../../core/instance/instance_client.dart';
import '../semantic_match.dart';
import '../semantic_search_repository.dart';
import 'paperless_ai_documents_json.dart';

/// [SemanticSearchRepository] of a Paperless-AI Instance.
class PaperlessAiSemanticSearchRepository implements SemanticSearchRepository {
  const PaperlessAiSemanticSearchRepository(this._client);

  final InstanceClient _client;

  /// `POST /api/rag/search`: the Instance limits it to what the key may
  /// read.
  @override
  Future<List<SemanticMatch>> semanticSearch(String text) async =>
      parsePaperlessAiSemanticMatches(
        await _client.postJson('/api/rag/search', {'query': text}),
      );
}
