import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/features/documents_provider/background/archive_channel.dart';
import 'package:paperless_ai/features/documents_provider/data/archive_browser.dart';
import 'package:paperless_ai/l10n/generated/app_localizations_en.dart';

import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late FakeInstance instance;
  late ArchiveChannel channel;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('archive_channel');
    addTearDown(() => temp.deleteSync(recursive: true));
    instance = FakeInstance()
      ..documents = [const FakeDocument(1, title: 'Rent')];
    final l10n = AppLocalizationsEn();
    final browser = ArchiveBrowser(
      testContainer(
        instance: instance,
        store: FakeCredentialStore()
          ..accounts = AccountList(
            accounts: [
              Account(id: 'anna', credentials: fakeInstanceCredentials),
            ],
            activeId: 'anna',
          ),
      ),
      l10n: l10n,
    );
    addTearDown(browser.close);
    channel = ArchiveChannel(
      browser,
      l10n: l10n,
      directory: () async => Directory('${temp.path}/files'),
    );
  });

  Future<Object?> ask(String method, Map<String, Object?> arguments) =>
      channel.handle(MethodCall(method, {'account': 'anna', ...arguments}));

  test('a folder is sent as plain values the channel can carry', () async {
    final page = await ask('list', {'id': 'all'});
    const codec = StandardMethodCodec();
    expect(() => codec.encodeSuccessEnvelope(page), returnsNormally);
    expect((page! as Map)['entries'], [containsPair('name', 'Rent.pdf')]);
  });

  test('a file is handed over by path', () async {
    final opened = await ask('open', {
      'id': 'doc/1',
      'mimeType': 'application/pdf',
    }) as Map;
    expect(
      File(opened['path'] as String).readAsBytesSync(),
      FakeInstance.fileBytes(instance.documents.single),
    );
    await channel.cleanUp();
    expect(File(opened['path'] as String).existsSync(), isFalse);
  });

  Matcher fails(String code, Matcher message) => throwsA(
    isA<PlatformException>()
        .having((e) => e.code, 'code', code)
        .having((e) => e.message, 'message', message),
  );

  test('what is gone is told apart from what failed', () async {
    for (final (method, id) in [
      ('list', 'nope'),
      ('open', 'doc/99'),
      ('open', 'tags'),
      ('delete', 'tag/5'),
    ]) {
      await expectLater(ask(method, {'id': id}), fails('not_found', isNull));
    }
    instance.networkFailure = FakeNetworkFailure.unreachable;
    await expectLater(
      ask('list', {'id': 'tags'}),
      fails('failed', equals(AppLocalizationsEn().errorUnreachable)),
    );
  });
}
