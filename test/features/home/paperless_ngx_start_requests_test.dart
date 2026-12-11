import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_documents_json.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_app.dart';

void main() {
  testWidgets('on start with a Paperless-ngx Account the app reads each '
      'name list once, in one page, counts without selection data and asks '
      'only for the fields a Document row needs', (tester) async {
    final ngx = FakeNgxInstance()
      ..tags = const [FakeNgxItem(id: 1, name: 'Invoice')]
      ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
      ..documents = [
        FakeNgxDocument(
          id: 1,
          title: 'Power bill',
          created: '2026-01-10',
          added: '2026-01-11T08:00:00+01:00',
          tags: [1],
          correspondent: 5,
        ),
      ];
    final account = Account(
      id: 'ngx',
      credentials: Credentials(
        url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
        apiKey: FakeNgxInstance.validToken,
        instanceType: InstanceType.paperlessNgx,
      ),
      username: FakeNgxInstance.validUsername,
    );

    await pumpTestApp(
      tester,
      locale: const Locale('en'),
      httpAdapter: ngx,
      store: FakeCredentialStore()
        ..accounts = AccountList(accounts: [account], activeId: 'ngx'),
    );

    for (final path in [
      '/api/tags/',
      '/api/correspondents/',
      '/api/document_types/',
      '/api/custom_fields/',
    ]) {
      final requests = ngx.requests.where((r) => r.uri.path == path);
      expect(requests, hasLength(1), reason: path);
      expect(
        requests.single.uri.queryParameters['page_size'],
        '${PaperlessNgxClient.maxPageSize}',
        reason: path,
      );
    }

    final documentPages = [
      for (final r in ngx.requests)
        if (r.uri.path == '/api/documents/') r.uri.queryParameters,
    ];
    expect(documentPages, isNotEmpty);
    for (final query in documentPages) {
      expect(query, isNot(contains('include_selection_data')));
      expect(query['fields'], anyOf('id', paperlessNgxDocumentRowFields));
    }
  });
}
