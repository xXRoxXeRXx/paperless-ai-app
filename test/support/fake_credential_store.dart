import 'package:paperless_ai/core/cache/app_cache.dart';
import 'package:paperless_ai/core/credentials/credential_store.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';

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

/// Records whether the app wiped its cached data.
class FakeAppCache implements AppCache {
  int clears = 0;

  @override
  Future<void> clear() async => clears++;
}
