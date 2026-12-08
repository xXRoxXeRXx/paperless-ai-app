import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import 'fake_instance.dart';

/// Credentials of the [FakeInstance] with its valid API Key, as a
/// connected device keeps them.
final fakeInstanceCredentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// In-memory stand-in for the Keychain / Keystore (device seam).
///
/// Given [credentials], it holds them as one active Account, as a device
/// that signed in with a single-account version of the app does.
class FakeCredentialStore implements CredentialStore {
  FakeCredentialStore([Credentials? credentials]) {
    stored = credentials;
  }

  AccountList accounts = AccountList.empty;
  int writes = 0;

  /// When set, [write] throws this, as secure storage that fails does.
  Object? writeError;

  /// The credentials of the active Account; null when there is none.
  Credentials? get stored => accounts.active?.credentials;

  /// Replaces every Account with one active Account holding [credentials],
  /// or none when null.
  set stored(Credentials? credentials) {
    accounts = credentials == null
        ? AccountList.empty
        : AccountList(
            accounts: [Account(id: Account.legacyId, credentials: credentials)],
            activeId: Account.legacyId,
          );
  }

  @override
  Future<AccountList> read() async => accounts;

  @override
  Future<void> write(AccountList accounts) async {
    if (writeError case final error?) throw error;
    writes++;
    this.accounts = accounts;
  }

  @override
  Future<void> clear() async => accounts = AccountList.empty;
}

/// Bob's API Key at the [FakeInstance]; add it to its `keys` to use it.
const fakeBobApiKey = 'pai_bbbb2222_B0bB0bB0bB0bB0bB0bB0bB0b';

/// Two Accounts at the [FakeInstance]: Anna (`a1`, active, with
/// [FakeInstance.validKey]) and Bob (`b2`, with [fakeBobApiKey]).
FakeCredentialStore twoAccountsStore() {
  final url = InstanceUrl.parse(FakeInstance.baseUrl);
  return FakeCredentialStore()
    ..accounts = AccountList(
      accounts: [
        Account(
          id: 'a1',
          credentials: Credentials(url: url, apiKey: FakeInstance.validKey),
          username: 'anna',
        ),
        Account(
          id: 'b2',
          credentials: Credentials(url: url, apiKey: fakeBobApiKey),
          username: 'bob',
        ),
      ],
      activeId: 'a1',
    );
}
