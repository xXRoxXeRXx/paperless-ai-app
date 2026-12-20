import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_client_factory.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/data/upload_repository.dart';

import '../../../support/client_certificates.dart';
import '../../../support/fake_credential_store.dart';
import '../../../support/fake_instance.dart';
import '../../../support/fake_ngx_instance.dart';
import '../../../support/host_routing_adapter.dart';
import '../../../support/test_container.dart';

UploadFile _pdf(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name')),
  name: name,
);

/// A second Paperless-AI Instance, on its own host.
const _otherAiUrl = 'https://other.instance';
const _otherAiKey = 'pai_ffff0000_0therS3cret0therS3cret0';

final _aiAccount = Account(
  id: 'ai',
  credentials: Credentials(
    url: InstanceUrl.parse(FakeInstance.baseUrl),
    apiKey: FakeInstance.validKey,
  ),
);

final _otherAiAccount = Account(
  id: 'other-ai',
  credentials: Credentials(
    url: InstanceUrl.parse(_otherAiUrl),
    apiKey: _otherAiKey,
  ),
);

final _ngxAccount = Account(
  id: 'ngx',
  credentials: Credentials(
    url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
    apiKey: FakeNgxInstance.validToken,
    instanceType: InstanceType.paperlessNgx,
  ),
);

/// Records the host and secret header of every request before handing it
/// to the fake Instance of its host.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._inner);

  final HttpClientAdapter _inner;
  final List<({String host, String? apiKey, String? token})> sent = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final headers = {
      for (final e in options.headers.entries)
        e.key.toLowerCase(): e.value?.toString(),
    };
    sent.add((
      host: options.uri.host,
      apiKey: headers['x-api-key'],
      token: headers['authorization'],
    ));
    return _inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late FakeInstance ai;
  late FakeInstance otherAi;
  late FakeNgxInstance ngx;
  late _RecordingAdapter network;

  setUp(() {
    ai = FakeInstance();
    otherAi = FakeInstance(keys: {_otherAiKey: const FakeApiKey()});
    ngx = FakeNgxInstance();
    network = _RecordingAdapter(
      HostRoutingAdapter({
        Uri.parse(FakeInstance.baseUrl).host: ai,
        Uri.parse(_otherAiUrl).host: otherAi,
        Uri.parse(FakeNgxInstance.baseUrl).host: ngx,
      }),
    );
  });

  group('without Riverpod', () {
    InstanceClientFactory clients({List<ClientCertificate?>? presented}) =>
        InstanceClientFactory(
          httpAdapters: (certificate, {required plainHttp}) {
            presented?.add(certificate);
            return network;
          },
        );

    test('a Paperless-AI Account uploads to its own Instance with its own '
        'API Key', () async {
      final repository = AccountUploadRepository(
        _otherAiAccount.credentials,
        clients(),
      );
      addTearDown(repository.close);

      final result = await repository.upload(
        _pdf('Letter.pdf'),
        idempotencyKey: 'key-1',
      );

      expect(result, isA<UploadStored>());
      expect(otherAi.uploads.single.fileName, 'Letter.pdf');
      expect(otherAi.uploads.single.idempotencyKey, 'key-1');
      expect(ai.uploads, isEmpty);
      expect(ngx.requests, isEmpty);
      expect(network.sent, isNotEmpty);
      for (final request in network.sent) {
        expect(request.host, 'other.instance');
        expect(request.apiKey, _otherAiKey);
        expect(request.token, isNull);
      }
    });

    test('a Paperless-ngx Account uploads to its own Instance with its own '
        'API Token', () async {
      final repository = AccountUploadRepository(
        _ngxAccount.credentials,
        clients(),
      );
      addTearDown(repository.close);

      final result = await repository.upload(
        _pdf('Letter.pdf'),
        idempotencyKey: 'key-1',
      );

      expect(result, isA<UploadForwarded>());
      expect(ngx.uploads.single.fileName, 'Letter.pdf');
      expect(ai.uploads, isEmpty);
      expect(otherAi.uploads, isEmpty);
      for (final request in network.sent) {
        expect(request.host, 'fake.ngx');
        expect(request.token, 'Token ${FakeNgxInstance.validToken}');
        expect(request.apiKey, isNull);
      }
    });

    test('follows the Processing Status on the Account\'s Instance', () async {
      final repository = AccountUploadRepository(
        _otherAiAccount.credentials,
        clients(),
      );
      addTearDown(repository.close);
      final stored = await repository.upload(
        _pdf('a.pdf'),
        idempotencyKey: 'k',
      ) as UploadStored;
      otherAi.setStatus(stored.documentId, 'processed');

      final update = await repository.fetchProcessingUpdate(stored.target);

      expect(update?.status, ProcessingStatus.processed);
      expect(network.sent.map((r) => r.host).toSet(), {'other.instance'});
    });

    test('presents the Account\'s Client Certificate', () async {
      final certificate = await testClientCertificate();
      final presented = <ClientCertificate?>[];
      final credentials = Credentials(
        url: InstanceUrl.parse(_otherAiUrl),
        apiKey: _otherAiKey,
        clientCertificate: certificate,
      );

      AccountUploadRepository(
        credentials,
        clients(presented: presented),
      ).close();

      expect(presented, [same(certificate)]);
    });
  });

  group('next to the active Account', () {
    test('uploads through a non-active Account reach only its Instance, '
        'and manual uploads still go to the active one', () async {
      final container = testContainer(
        httpAdapter: network,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [_aiAccount, _otherAiAccount, _ngxAccount],
            activeId: _aiAccount.id,
          ),
      );
      await container.read(connectionControllerProvider.future);
      final factory = container.read(instanceClientFactoryProvider);

      for (final account in [_otherAiAccount, _ngxAccount]) {
        final repository = AccountUploadRepository(
          account.credentials,
          factory,
        );
        addTearDown(repository.close);
        await repository.upload(
          _pdf('${account.id}.pdf'),
          idempotencyKey: account.id,
        );
      }

      expect(ai.uploads, isEmpty);
      expect(otherAi.uploads.single.fileName, 'other-ai.pdf');
      expect(ngx.uploads.single.fileName, 'ngx.pdf');
      expect(network.sent.where((r) => r.host == 'fake.instance'), isEmpty);
      expect(
        network.sent.where((r) => r.apiKey == FakeInstance.validKey),
        isEmpty,
      );

      // The active Account and its repository are untouched.
      final status = container.read(connectionControllerProvider).value;
      expect((status! as Connected).account.id, _aiAccount.id);
      await container
          .read(uploadRepositoryProvider)!
          .upload(_pdf('manual.pdf'), idempotencyKey: 'manual');
      expect(ai.uploads.single.fileName, 'manual.pdf');
      expect(otherAi.uploads, hasLength(1));
      expect(ngx.uploads, hasLength(1));
    });
  });
}
