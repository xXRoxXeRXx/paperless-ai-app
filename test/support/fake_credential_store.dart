import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';

export 'fake_app_cache.dart';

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
