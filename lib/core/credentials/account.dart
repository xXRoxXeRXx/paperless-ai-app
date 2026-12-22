import 'dart:math';

import '../instance/instance_error.dart';
import '../instance/instance_url.dart';
import 'credentials.dart';

/// One Account the app is signed in with: an Instance and the API Key (or
/// API Token) of one user there. The app keeps several and works with one at a time, the
/// active Account.
class Account {
  const Account({
    required this.id,
    required this.credentials,
    this.username,
    this.displayName,
    this.hasChat = false,
  });

  /// The id of the Account an earlier, single-account version of the app
  /// stored. Its local data keeps the unscoped names it had then (see
  /// [accountScoped]), so updating the app loses none of it.
  static const legacyId = 'default';

  /// A new random id: lower-case letters and digits only, so it can name
  /// files and keys.
  static String newId([Random? random]) {
    final r = random ?? Random.secure();
    return [for (var i = 0; i < 16; i++) r.nextInt(16).toRadixString(16)]
        .join();
  }

  /// Stable local id. Names the Account's local data; never sent anywhere.
  final String id;

  final Credentials credentials;

  /// The user behind the API Key, as last seen; null when the Instance
  /// reported no user (for example with a legacy global key) or before the
  /// Instance was asked.
  final String? username;

  /// The user's display name, as last seen.
  final String? displayName;

  /// Whether chat was available when the Capabilities of a Paperless-ngx
  /// Instance were last detected, so its navigation is right from the start
  /// and offline. Unused on Paperless-AI, which always shows its Chat tab.
  final bool hasChat;

  /// How to address the user: the display name, or else the username.
  String? get userName => displayName ?? username;

  /// Whether this Account is the same user at the same Instance as
  /// [username] at [url], so signing in again replaces it.
  bool isSameUser(InstanceUrl url, String? username) =>
      credentials.url.toString() == url.toString() && this.username == username;

  /// This Account with [credentials] and the user as the Instance last
  /// reported them; [hasChat] stays as it is when null.
  Account withSession(
    Credentials credentials, {
    required String? username,
    required String? displayName,
    bool? hasChat,
  }) => Account(
    id: id,
    credentials: credentials,
    username: username,
    displayName: displayName,
    hasChat: hasChat ?? this.hasChat,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'url': credentials.url.toString(),
    'apiKey': credentials.apiKey,
    'instanceType': credentials.instanceType.name,
    'keyOrigin': credentials.keyOrigin.name,
    if (credentials.proxyHeaders.isNotEmpty)
      'proxyHeaders': credentials.proxyHeaders.toJson(),
    if (credentials.clientCertificate case final certificate?)
      'clientCertificate': certificate.toJson(),
    if (username != null) 'username': username,
    if (displayName != null) 'displayName': displayName,
    if (hasChat) 'hasChat': true,
  };

  /// Null when [json] is no readable Account.
  static Account? tryParse(Object? json) {
    if (json
        case {
          'id': final String id,
          'url': final String url,
          'apiKey': final String apiKey,
        }
        when id.isNotEmpty && apiKey.isNotEmpty) {
      try {
        return Account(
          id: id,
          credentials: Credentials(
            url: InstanceUrl.stored(url),
            apiKey: apiKey,
            // Missing on Accounts stored before Instance Types existed.
            instanceType: InstanceType.fromName(json['instanceType']),
            // Missing on Accounts stored before Proxy Headers existed.
            proxyHeaders: ProxyHeaders.stored(json['proxyHeaders']),
            // Missing on Accounts without one.
            clientCertificate: ClientCertificate.stored(
              json['clientCertificate'],
            ),
            // Missing on Accounts stored before pasted API Keys existed.
            keyOrigin: KeyOrigin.fromName(json['keyOrigin']),
          ),
          username: json['username'] is String
              ? json['username'] as String
              : null,
          displayName: json['displayName'] is String
              ? json['displayName'] as String
              : null,
          hasChat: json['hasChat'] == true,
        );
      } on InstanceError {
        return null;
      }
    }
    return null;
  }

  /// Never prints the API Key.
  @override
  String toString() => 'Account($id, ${credentials.url})';
}

/// Every Account on the device, in the order they were added, and which one
/// is active.
class AccountList {
  const AccountList({this.accounts = const [], this.activeId});

  static const empty = AccountList();

  final List<Account> accounts;
  final String? activeId;

  /// The active Account; null when there is none.
  Account? get active => accounts.where((a) => a.id == activeId).firstOrNull;

  /// The Account with [id]; null when there is none.
  Account? byId(String id) => accounts.where((a) => a.id == id).firstOrNull;
}

/// [name] of a store, key or folder holding [accountId]'s local data. The
/// legacy Account keeps the plain [name].
String accountScoped(String name, String accountId) =>
    accountId == Account.legacyId ? name : '$name-$accountId';
