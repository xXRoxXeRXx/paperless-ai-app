import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';

import 'fake_instance.dart';

export 'fake_app_cache.dart';

/// Credentials of the [FakeInstance] with its valid API Key, as a
/// connected device keeps them.
final fakeInstanceCredentials = Credentials(
  url: InstanceUrl.parse(FakeInstance.baseUrl),
  apiKey: FakeInstance.validKey,
);

/// In-memory stand-in for the Keychain / Keystore (device seam).
class FakeCredentialStore implements CredentialStore {
  FakeCredentialStore([this.stored]);

  Credentials? stored;
  int writes = 0;

  @override
  Future<Credentials?> read() async => stored;

  @override
  Future<void> write(Credentials credentials) async {
    writes++;
    stored = credentials;
  }

  @override
  Future<void> clear() async => stored = null;
}
