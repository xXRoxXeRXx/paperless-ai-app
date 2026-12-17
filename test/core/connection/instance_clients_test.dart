import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/search_history/search_history_controller.dart';

import '../../support/client_certificates.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/test_container.dart';

final _ngxCredentials = Credentials(
  url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
  apiKey: FakeNgxInstance.validToken,
  instanceType: InstanceType.paperlessNgx,
);

void main() {
  test('the clients of an Account present its Client Certificate', () async {
    final certificate = await testClientCertificate();
    final presented = <ClientCertificate?>[];
    final ngx = FakeNgxInstance();
    final container = testContainer(
      httpAdapter: ngx,
      presentedCertificates: presented,
      store: FakeCredentialStore(
        Credentials(
          url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
          apiKey: FakeNgxInstance.validToken,
          instanceType: InstanceType.paperlessNgx,
          clientCertificate: certificate,
        ),
      ),
    );
    await container.read(connectionControllerProvider.future);

    container.read(paperlessNgxClientProvider);

    expect(presented, isNotEmpty);
    expect(presented, everyElement(same(certificate)));
  });

  test('the Paperless-AI client presents the Client Certificate too', () async {
    final certificate = await testClientCertificate();
    final presented = <ClientCertificate?>[];
    final container = testContainer(
      presentedCertificates: presented,
      store: FakeCredentialStore(
        Credentials(
          url: fakeInstanceCredentials.url,
          apiKey: fakeInstanceCredentials.apiKey,
          clientCertificate: certificate,
        ),
      ),
    );
    await container.read(connectionControllerProvider.future);

    container.read(instanceClientProvider);

    expect(presented, isNotEmpty);
    expect(presented, everyElement(same(certificate)));
  });

  test('a Paperless-AI Account gets the Paperless-AI client only', () async {
    final container = testContainer(
      store: FakeCredentialStore(fakeInstanceCredentials),
    );
    await container.read(connectionControllerProvider.future);

    expect(container.read(connectedCredentialsProvider), isNotNull);
    expect(container.read(instanceClientProvider), isNotNull);
    expect(container.read(paperlessNgxClientProvider), isNull);
  });

  test('a Paperless-ngx Account gets the Paperless-ngx client only, and it '
      'talks to its Instance with the API Token', () async {
    final ngx = FakeNgxInstance();
    final container = testContainer(
      httpAdapter: ngx,
      store: FakeCredentialStore(_ngxCredentials),
    );
    await container.read(connectionControllerProvider.future);

    expect(container.read(connectedCredentialsProvider), _ngxCredentials);
    expect(container.read(instanceClientProvider), isNull);
    final client = container.read(paperlessNgxClientProvider)!;
    expect(client.url.toString(), FakeNgxInstance.baseUrl);

    await client.getJson('/api/ui_settings/');
    expect(
      ngx.requests.single.headers['authorization'],
      'Token ${FakeNgxInstance.validToken}',
    );
  });

  test('the clients of an Account send its Proxy Headers', () async {
    final ngx = FakeNgxInstance();
    final credentials = Credentials(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      apiKey: FakeNgxInstance.validToken,
      instanceType: InstanceType.paperlessNgx,
      proxyHeaders: ProxyHeaders.parse([('X-Proxy-Auth', 'Basic abc')]),
    );
    final container = testContainer(
      httpAdapter: ngx,
      store: FakeCredentialStore(credentials),
    );
    await container.read(connectionControllerProvider.future);

    await container
        .read(paperlessNgxClientProvider)!
        .getJson('/api/ui_settings/');

    final headers = ngx.requests.single.headers;
    expect(headers['X-Proxy-Auth'], 'Basic abc');
    expect(headers['authorization'], 'Token ${FakeNgxInstance.validToken}');
  });

  test('disconnected, there is no client and no credentials', () async {
    final container = testContainer(store: FakeCredentialStore());
    await container.read(connectionControllerProvider.future);

    expect(container.read(connectedCredentialsProvider), isNull);
    expect(container.read(instanceClientProvider), isNull);
    expect(container.read(paperlessNgxClientProvider), isNull);
  });

  test('Recent Searches load on a Paperless-ngx Account, which has no '
      'Paperless-AI client', () async {
    final container = testContainer(
      httpAdapter: FakeNgxInstance(),
      store: FakeCredentialStore(_ngxCredentials),
    );
    await container.read(connectionControllerProvider.future);
    await container
        .read(searchHistoryProvider(SearchKind.keyword).notifier)
        .record('invoice');

    expect(
      await container.read(searchHistoryProvider(SearchKind.keyword).future),
      ['invoice'],
    );
  });
}
