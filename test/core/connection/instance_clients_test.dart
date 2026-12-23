import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_connection.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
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

PaperlessNgxClient _ngxClient(ProviderContainer container) =>
    (container.read(instanceConnectionProvider)! as PaperlessNgxConnection)
        .client;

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

    container.read(instanceConnectionProvider);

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
    final connection = container.read(instanceConnectionProvider);
    expect(connection, isA<PaperlessAiConnection>());
    expect(
      container.read(instanceClientProvider),
      same((connection! as PaperlessAiConnection).client),
    );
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
    final client = _ngxClient(container);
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

    await _ngxClient(container).getJson('/api/ui_settings/');

    final headers = ngx.requests.single.headers;
    expect(headers['X-Proxy-Auth'], 'Basic abc');
    expect(headers['authorization'], 'Token ${FakeNgxInstance.validToken}');
  });

  test('disconnected, there is no client and no credentials', () async {
    final container = testContainer(store: FakeCredentialStore());
    await container.read(connectionControllerProvider.future);

    expect(container.read(connectedCredentialsProvider), isNull);
    expect(container.read(instanceClientProvider), isNull);
    expect(container.read(instanceConnectionProvider), isNull);
  });

  test('switching Accounts closes the old connection and opens one of the '
      'other Instance Type; a remembered user does neither', () async {
    final container = testContainer(
      httpAdapter: FakeNgxInstance(),
      store: FakeCredentialStore()
        ..accounts = AccountList(
          accounts: [
            Account(id: 'ngx', credentials: _ngxCredentials),
            Account(id: 'ai', credentials: fakeInstanceCredentials),
          ],
          activeId: 'ngx',
        ),
    );
    await container.read(connectionControllerProvider.future);
    final controller = container.read(connectionControllerProvider.notifier);
    container.listen(instanceConnectionProvider, (_, _) {});
    final ngx = container.read(instanceConnectionProvider)!;
    var closed = false;
    ngx.permissionErrors.listen(null, onDone: () => closed = true);

    await controller.rememberUser('ngx', const SessionUser(username: 'anna'));
    await pumpEventQueue();
    expect(container.read(instanceConnectionProvider), same(ngx));
    expect(closed, isFalse);

    await controller.switchAccount('ai');
    final ai = container.read(instanceConnectionProvider);
    await pumpEventQueue();
    expect(ai, isA<PaperlessAiConnection>());
    expect(closed, isTrue);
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
