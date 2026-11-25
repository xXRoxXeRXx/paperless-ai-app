import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../instance/instance_error.dart';
import '../instance/instance_url.dart';
import 'credentials.dart';

/// Device seam for the Instance URL and API Key.
abstract interface class CredentialStore {
  /// The stored credentials, or null when the app is not connected.
  Future<Credentials?> read();

  Future<void> write(Credentials credentials);

  /// Removes everything this store holds.
  Future<void> clear();
}

/// Keeps the credentials in the iOS Keychain / Android Keystore.
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const _urlKey = 'instance_url';
  static const _apiKeyKey = 'instance_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<Credentials?> read() async {
    final url = await _storage.read(key: _urlKey);
    final apiKey = await _storage.read(key: _apiKeyKey);
    if (url == null || apiKey == null || apiKey.isEmpty) return null;
    try {
      return Credentials(url: InstanceUrl.parse(url), apiKey: apiKey);
    } on InstanceError {
      return null;
    }
  }

  @override
  Future<void> write(Credentials credentials) async {
    await _storage.write(key: _urlKey, value: credentials.url.toString());
    await _storage.write(key: _apiKeyKey, value: credentials.apiKey);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _urlKey);
    await _storage.delete(key: _apiKeyKey);
  }
}

/// The credential store. Tests override it with a fake.
final credentialStoreProvider = Provider<CredentialStore>(
  (ref) => SecureCredentialStore(),
);
