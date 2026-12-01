import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/scope_probe.dart';

import '../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;

  ScopeProbe probeWith(Set<String> scopes) {
    instance.keys[FakeInstance.validKey] = FakeApiKey(scopes: scopes);
    return ScopeProbe(
      InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: instance,
      ),
    );
  }

  setUp(() => instance = FakeInstance());

  test('probeScopes finds every scope of a full key', () async {
    final scopes = await probeWith(FakeApiKey.allScopes).probeScopes();

    expect(scopes.read, isTrue);
    expect(scopes.write, isTrue);
    expect(scopes.chat, isTrue);
    expect(scopes.upload, isTrue);
    expect(scopes.delete, isTrue);
    expect(scopes.metadata, isTrue);
  });

  test('probeScopes reports only the scopes the key has', () async {
    final scopes = await probeWith({'read', 'chat'}).probeScopes();

    expect(scopes.read, isTrue);
    expect(scopes.write, isFalse);
    expect(scopes.chat, isTrue);
    expect(scopes.upload, isFalse);
    expect(scopes.delete, isFalse);
    expect(scopes.metadata, isFalse);
  });

  test('probeScopes reports a key without read as missing read', () async {
    final scopes = await probeWith({'chat'}).probeScopes();

    expect(scopes.read, isFalse);
    expect(scopes.chat, isTrue);
  });

  test(
    'probeScopes treats 404/409 on bulk endpoint as missing write',
    () async {
      instance.failRequest = (options) =>
          options.uri.path == '/api/documents/bulk' ? 404 : null;

      final scopes = await probeWith(FakeApiKey.allScopes).probeScopes();

      expect(scopes.read, isTrue);
      expect(scopes.write, isFalse);
      expect(scopes.delete, isTrue);
    },
  );

  test(
    'probeScopes treats 404/409 on tags endpoint as missing metadata',
    () async {
      instance.failRequest = (options) =>
          options.method == 'POST' && options.uri.path == '/api/tags'
          ? 404
          : null;

      final scopes = await probeWith(FakeApiKey.allScopes).probeScopes();

      expect(scopes.read, isTrue);
      expect(scopes.metadata, isFalse);
    },
  );

  test('checkReadAccess passes for a key that may read', () async {
    await probeWith({'read'}).checkReadAccess();
  });

  test('checkReadAccess throws MissingScopeError without read', () async {
    await expectLater(
      probeWith({'chat'}).checkReadAccess(),
      throwsA(isA<MissingScopeError>()),
    );
  });
}
