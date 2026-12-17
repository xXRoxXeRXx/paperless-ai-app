import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/clock/now.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/watched_folders/presentation/watched_folders_controller.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_folder_access.dart';
import '../../support/fake_instance.dart';
import '../../support/fake_ngx_instance.dart';
import '../../support/fake_watched_folder_store.dart';
import '../../support/test_container.dart';

String _sha256(String content) =>
    sha256.convert(utf8.encode(content)).toString();
String _md5(String content) => md5.convert(utf8.encode(content)).toString();

/// Waits until [done] holds, for at most five seconds.
Future<void> _eventually(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

const _held = '%PDF-1.4 already on the Instance';
const _new = '%PDF-1.4 new';

/// Before queueing a file the upload record does not have, a sync asks the
/// Instance whether it holds it already.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFolderAccess device;
  late FakeWatchedFolderStore store;

  setUp(() {
    device = FakeFolderAccess();
    store = FakeWatchedFolderStore();
  });

  Future<ProviderContainer> connect({
    FakeInstance? instance,
    FakeNgxInstance? ngx,
  }) async {
    final container = testContainer(
      httpAdapter: ngx ?? instance,
      store: FakeCredentialStore(
        ngx == null
            ? fakeInstanceCredentials
            : Credentials(
                url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
                apiKey: FakeNgxInstance.validToken,
                instanceType: InstanceType.paperlessNgx,
              ),
      ),
      folders: device,
      watchedFolders: store,
    );
    await container.read(connectionControllerProvider.future);
    await container.read(capabilitiesProvider.future);
    return container;
  }

  /// Watches a folder holding a file the Instance has and a new one, and
  /// waits until the new one is uploaded.
  Future<WatchedFolderSyncResult> syncBoth(ProviderContainer c) async {
    device.nextPick = device.addFolder('Scans', {
      'Held.pdf': _held,
      'New.pdf': _new,
    });
    final picked = (await device.pick())!;
    final sync = c.read(watchedFolderSyncProvider);
    await sync.add(picked, uploadExisting: false);
    // Only new files from here on: forget them, so both count as new.
    await store.update((s) => s.copyWith(uploaded: {}));
    final result = await sync.sync();
    await _eventually(
      () => c
          .read(uploadControllerProvider)
          .items
          .every(
            (i) =>
                i.stage != UploadStage.waiting &&
                i.stage != UploadStage.sending,
          ),
    );
    return result;
  }

  group('Paperless-AI 4.9.1 or newer', () {
    test('a file the Built-in Archive holds is recorded, not uploaded; the '
        'new ones are asked about in one request', () async {
      final instance = FakeInstance(version: '4.9.1');
      instance.filesHeld[_sha256(_held)] = 7;
      final c = await connect(instance: instance);

      final result = await syncBoth(c);

      expect(result.queued, 1);
      expect(instance.uploads.map((u) => u.fileName), ['New.pdf']);
      expect(store.state.uploaded, {_sha256(_held), _sha256(_new)});
      expect(instance.lookups, [
        unorderedEquals([_sha256(_held), _sha256(_new)]),
      ]);
    });

    test('asks in batches of 1,000', () async {
      final instance = FakeInstance(version: '4.9.1');
      final c = await connect(instance: instance);
      final repository = c.read(uploadRepositoryProvider)!;
      final files = [
        for (var i = 0; i < 1001; i++)
          FileChecksums(
            sha256: _sha256('file $i'),
            md5: () async => fail('Paperless-AI needs no MD5'),
          ),
      ];
      instance.filesHeld[_sha256('file 1000')] = 9;

      final held = await repository.filesHeld(files);

      expect(instance.lookups.map((l) => l.length), [1000, 1]);
      expect(held, {_sha256('file 1000')});
    });

    test('Companion Mode in front of Paperless-ngx 2.x answers 409: the '
        'files are uploaded, and nothing is shown', () async {
      final instance = FakeInstance(
        version: '4.9.1',
        archiveMode: FakeArchiveMode.paperless,
      )..companionInFrontOfNgx2 = true;
      final c = await connect(instance: instance);

      final result = await syncBoth(c);

      expect(instance.lookups, hasLength(1));
      expect(result.queued, 2);
      expect(instance.uploads, hasLength(2));
    });
  });

  test('Paperless-AI older than 4.9.1 is not asked: the files are '
      'uploaded and its answer decides', () async {
    final instance = FakeInstance(version: '4.9.0');
    instance.filesHeld[_sha256(_held)] = 7;
    instance.uploadOutcome = (name) => name == 'Held.pdf'
        ? FakeUploadOutcome.duplicate
        : FakeUploadOutcome.stored;
    final c = await connect(instance: instance);

    final result = await syncBoth(c);

    expect(instance.lookups, isEmpty);
    expect(
      instance.requests.where((r) => r.path.endsWith('/documents/lookup')),
      isEmpty,
    );
    expect(result.queued, 2);
    expect(store.state.uploaded, {_sha256(_held), _sha256(_new)});
  });

  test('a key that may not read Documents is not asked', () async {
    // Companion Mode: no Library is needed to upload.
    final instance = FakeInstance(
      version: '4.9.1',
      archiveMode: FakeArchiveMode.paperless,
      keys: {
        FakeInstance.validKey: const FakeApiKey(scopes: {'upload'}),
      },
    );
    final c = await connect(instance: instance);

    final result = await syncBoth(c);

    expect(instance.lookups, isEmpty);
    expect(result.queued, 2);
  });

  test('hashes already in the upload record cause no lookup', () async {
    final instance = FakeInstance(version: '4.9.1');
    final c = await connect(instance: instance);
    device.nextPick = device.addFolder('Scans', {'Letter.pdf': _held});
    final sync = c.read(watchedFolderSyncProvider);
    await sync.add((await device.pick())!, uploadExisting: false);

    final result = await sync.sync();

    expect(result.queued, 0);
    expect(instance.lookups, isEmpty);
  });

  List<String> checksumQueries(FakeNgxInstance ngx) => [
    for (final r in ngx.requests)
      if (r.uri.queryParameters['checksum__iexact'] case final String c) c,
  ];

  test('Paperless-ngx 3.x is asked by SHA-256, one request per file', () async {
    final ngx = FakeNgxInstance(version: '3.1.0')
      ..documents = [
        FakeNgxDocument(id: 7, title: 'Held', checksum: _sha256(_held)),
      ];
    final c = await connect(ngx: ngx);

    final result = await syncBoth(c);

    expect(result.queued, 1);
    expect(
      ngx.requests.where((r) => r.path.contains('post_document')),
      hasLength(1),
    );
    expect(
      checksumQueries(ngx),
      unorderedEquals([_sha256(_held), _sha256(_new)]),
    );
    expect(store.state.uploaded, contains(_sha256(_held)));
  });

  test('Paperless-ngx 2.x is asked by MD5, computed for these files '
      'only', () async {
    final ngx = FakeNgxInstance(version: '2.20.0')
      ..documents = [
        FakeNgxDocument(id: 7, title: 'Held', checksum: _md5(_held)),
      ];
    final c = await connect(ngx: ngx);

    final result = await syncBoth(c);

    expect(result.queued, 1);
    expect(checksumQueries(ngx), unorderedEquals([_md5(_held), _md5(_new)]));
    // The upload record stays keyed by SHA-256.
    expect(store.state.uploaded, contains(_sha256(_held)));
    expect(store.state.uploaded, isNot(contains(_md5(_held))));
  });

  test('Companion Mode in front of Paperless-ngx 3.x finds the files it '
      'holds', () async {
    final instance = FakeInstance(
      version: '4.9.1',
      archiveMode: FakeArchiveMode.paperless,
    );
    instance.filesHeld[_sha256(_held)] = 7;
    final c = await connect(instance: instance);

    final result = await syncBoth(c);

    expect(result.queued, 1);
    expect(instance.uploads.map((u) => u.fileName), ['New.pdf']);
    expect(store.state.uploaded, contains(_sha256(_held)));
  });

  test('past the deadline the Instance is not asked, and files not asked '
      'about are not uploaded; the next sync asks', () async {
    final instance = FakeInstance(version: '4.9.1');
    instance.filesHeld[_sha256(_held)] = 7;
    final c = await connect(instance: instance);
    device.nextPick = device.addFolder('Scans', {
      'Held.pdf': _held,
      'New.pdf': _new,
    });
    final sync = c.read(watchedFolderSyncProvider);
    // Hashed and cached now, so the late sync reads no file.
    await sync.add((await device.pick())!, uploadExisting: false);
    await store.update((s) => s.copyWith(uploaded: {}));

    final late = await sync.sync(deadline: c.read(nowProvider)());

    expect(late.complete, isFalse);
    expect(late.queued, 0);
    expect(instance.lookups, isEmpty);
    expect(store.state.uploaded, isEmpty);

    final next = await sync.sync();

    expect(next.complete, isTrue);
    expect(next.queued, 1);
    expect(instance.lookups, hasLength(1));
  });

  test('on Paperless-ngx 2.x a file whose MD5 cannot be read is left out; '
      'the others are still asked about', () async {
    final ngx = FakeNgxInstance(version: '2.20.0')
      ..documents = [
        FakeNgxDocument(id: 7, title: 'Held', checksum: _md5(_held)),
      ];
    final c = await connect(ngx: ngx);
    final repository = c.read(uploadRepositoryProvider)!;

    final held = await repository.filesHeld([
      FileChecksums(
        sha256: _sha256('gone'),
        md5: () async => throw StateError('gone'),
      ),
      FileChecksums(sha256: _sha256(_held), md5: () async => _md5(_held)),
    ]);

    expect(held, {_sha256(_held)});
  });
}
