import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../instance/instance_error.dart';
import '../instance/instance_url.dart';
import 'account.dart';
import 'credentials.dart';

export 'account.dart' show Account, AccountList;

/// Device seam for the Accounts: each Instance URL and API Key, and which
/// Account is active.
abstract interface class CredentialStore {
  /// The stored Accounts; [AccountList.empty] when the app has none.
  Future<AccountList> read();

  /// Replaces the stored Accounts with [accounts].
  Future<void> write(AccountList accounts);

  /// Removes everything this store holds.
  Future<void> clear();
}

/// Keeps the Accounts in the iOS Keychain / Android Keystore, as one JSON
/// record.
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const _accountsKey = 'accounts';

  /// Where the single-account versions kept the one connection.
  static const _legacyUrlKey = 'instance_url';
  static const _legacyApiKeyKey = 'instance_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<AccountList> read() async {
    final raw = await _storage.read(key: _accountsKey);
    if (raw == null) return _readLegacy();
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return AccountList.empty;
    }
    if (json is! Map || json['accounts'] is! List) return AccountList.empty;
    final accounts = [
      for (final entry in json['accounts'] as List) ?Account.tryParse(entry),
    ];
    final activeId = json['active'];
    return AccountList(
      accounts: accounts,
      activeId: activeId is String ? activeId : null,
    );
  }

  /// The connection a single-account version stored, as the legacy Account.
  Future<AccountList> _readLegacy() async {
    final url = await _storage.read(key: _legacyUrlKey);
    final apiKey = await _storage.read(key: _legacyApiKeyKey);
    if (url == null || apiKey == null || apiKey.isEmpty) {
      return AccountList.empty;
    }
    try {
      final account = Account(
        id: Account.legacyId,
        credentials: Credentials(url: InstanceUrl.stored(url), apiKey: apiKey),
      );
      return AccountList(accounts: [account], activeId: account.id);
    } on InstanceError {
      return AccountList.empty;
    }
  }

  @override
  Future<void> write(AccountList accounts) async {
    await _storage.write(
      key: _accountsKey,
      value: jsonEncode({
        'active': accounts.activeId,
        'accounts': [for (final a in accounts.accounts) a.toJson()],
      }),
    );
    await _deleteLegacy();
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accountsKey);
    await _deleteLegacy();
  }

  Future<void> _deleteLegacy() async {
    await _storage.delete(key: _legacyUrlKey);
    await _storage.delete(key: _legacyApiKeyKey);
  }
}

/// The credential store. Tests override it with a fake.
final credentialStoreProvider = Provider<CredentialStore>(
  (ref) => SecureCredentialStore(),
);
