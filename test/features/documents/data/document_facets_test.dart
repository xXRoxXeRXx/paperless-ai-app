import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/paperless_ai/paperless_ai_documents_repository.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/documents/data/document_query.dart';
import 'package:paperless_ai/features/documents/data/documents_repository.dart';

import '../../../support/fake_app_cache.dart';
import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;

  DocumentsRepository repository() => PaperlessAiDocumentsRepository(
    client: InstanceClient(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
      httpAdapter: instance,
    ),
    cache: FakeAppCache(),
  );

  setUp(() => instance = FakeInstance());

  test('counts Documents per tag, correspondent and type', () async {
    instance.documents = const [
      FakeDocument(1, tags: [5, 7], correspondent: 3, documentType: 1),
      FakeDocument(2, tags: [5], correspondent: 4, documentType: 1),
      FakeDocument(3, tags: [], correspondent: null, documentType: null),
    ];

    final facets = await repository().fetchFacets(const DocumentQuery());

    expect(facets.tagCount(5), 2);
    expect(facets.tagCount(7), 1);
    expect(facets.correspondentCount(3), 1);
    expect(facets.correspondentCount(4), 1);
    expect(facets.documentTypeCount(1), 2);
    expect(facets.tagCount(99), isNull);
    expect(facets.total, 3);
  });

  test('counts only the Documents the query matches, without sort', () async {
    instance.documents = const [
      FakeDocument(1, title: 'Invoice ACME', tags: [5]),
      FakeDocument(2, title: 'Letter', tags: [5]),
    ];
    final query = const DocumentQuery(text: 'invoice', tags: TagFilter([5]));

    final facets = await repository().fetchFacets(query);

    expect(facets.tagCount(5), 1);
    final sent = instance.requests.last.uri;
    expect(sent.path, '/api/documents/facets');
    expect(sent.queryParameters, {'q': 'invoice', 'tags': '5'});
  });
}
