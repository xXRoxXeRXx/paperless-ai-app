import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Account account(String id, String url, {String? username}) => Account(
    id: id,
    credentials: Credentials(url: InstanceUrl.parse(url), apiKey: 'key-$id'),
    username: username,
  );

  test('nothing stored reads as no Accounts', () async {
    FlutterSecureStorage.setMockInitialValues({});

    final accounts = await SecureCredentialStore().read();

    expect(accounts.accounts, isEmpty);
    expect(accounts.active, isNull);
  });

  test('takes over the single connection an earlier version stored as the '
      'active Account, keeping its data', () async {
    FlutterSecureStorage.setMockInitialValues({
      'instance_url': 'https://old.example',
      'instance_api_key': 'old-key',
    });

    final accounts = await SecureCredentialStore().read();

    expect(accounts.accounts, hasLength(1));
    final active = accounts.active!;
    // The legacy id keeps the data an earlier version stored unscoped.
    expect(active.id, Account.legacyId);
    expect(active.credentials.url.toString(), 'https://old.example');
    expect(active.credentials.apiKey, 'old-key');
  });

  test('keeps several Accounts and which one is active', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureCredentialStore();

    await store.write(
      AccountList(
        accounts: [
          account('a1', 'https://one.example', username: 'anna'),
          account('b2', 'https://two.example'),
        ],
        activeId: 'b2',
      ),
    );
    final read = await SecureCredentialStore().read();

    expect([for (final a in read.accounts) a.id], ['a1', 'b2']);
    expect(read.accounts.first.username, 'anna');
    expect(read.active!.credentials.url.toString(), 'https://two.example');
    expect(read.active!.credentials.apiKey, 'key-b2');
  });

  test('writing drops the keys of an earlier version, and clear removes '
      'every Account', () async {
    FlutterSecureStorage.setMockInitialValues({
      'instance_url': 'https://old.example',
      'instance_api_key': 'old-key',
    });
    final store = SecureCredentialStore();

    await store.write(
      AccountList(
        accounts: [account('a1', 'https://one.example')],
        activeId: 'a1',
      ),
    );
    expect((await store.read()).accounts.single.id, 'a1');

    await store.clear();
    expect((await store.read()).accounts, isEmpty);
  });
}
