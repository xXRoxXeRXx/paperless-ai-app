import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../background/app_locks.dart';
import '../credentials/account.dart';
import '../instance/instance_connection.dart';
import '../upload/account_data_guard.dart';
import 'connection_controller.dart';

/// Work was cut off because the Account or its connection changed since it
/// started. Not an error to report: the user switched Accounts, signed out
/// or signed in again.
class AccountChanged implements Exception {
  const AccountChanged();

  @override
  String toString() => 'AccountChanged';
}

/// Work bound to the Account that was active when it started, such as a
/// delete that waits for the Instance.
///
/// The user may switch Accounts or sign out meanwhile, and the same id is
/// another Document in another Account. So the work sends its requests only
/// over the connection it started with ([read], [send]), changes what is on
/// screen only while its Account is active ([isActive]), and writes to the
/// device only while its Account is signed in ([writeLocal]).
///
/// A provider that starts work may be disposed before the work ends: check
/// `ref.mounted` as well before using its state.
class AccountWork {
  /// Starts work in the active Account. Without a connection there is none:
  /// the work is never active and writes nothing.
  factory AccountWork.start(Ref ref) {
    final container = ref.container;
    return AccountWork._(
      container,
      accountId: _activeAccountId(container),
      connection: container.read(instanceConnectionProvider),
      locks: container.read(appDataLocksProvider),
    );
  }

  AccountWork._(
    this._container, {
    required this.accountId,
    required this._connection,
    required this._locks,
  });

  final ProviderContainer _container;
  final InstanceConnection? _connection;
  final AppLocks _locks;

  /// The id of the Account the work belongs to; null when it started
  /// without a connection.
  final String? accountId;

  static String? _activeAccountId(ProviderContainer container) =>
      switch (container.read(connectionControllerProvider).value) {
        Connected(:final account) => account.id,
        _ => null,
      };

  /// The work's Account as it is known now; null once it is signed out.
  Account? get account =>
      switch (_container.read(connectionControllerProvider).value) {
        Connected(:final accounts) =>
          accounts.where((a) => a.id == accountId).firstOrNull,
        _ => null,
      };

  /// Whether the work's Account is the active one, so its result may be
  /// shown. True again after switching back.
  bool get isActive =>
      accountId != null && _activeAccountId(_container) == accountId;

  /// Whether the Account or its connection changed since the work started.
  /// Stays true after switching back: the old connection is closed, so no
  /// request of this work can succeed any more.
  bool get isCutOff =>
      _activeAccountId(_container) != accountId ||
      !identical(_container.read(instanceConnectionProvider), _connection);

  /// Reads [provider], such as a repository of the active Account. Throws
  /// [AccountChanged] once the work [isCutOff].
  T read<T>(ProviderListenable<T> provider) {
    if (isCutOff) throw const AccountChanged();
    return _container.read(provider);
  }

  /// Runs [request] to the Instance. When it fails and the work [isCutOff]
  /// by then, throws [AccountChanged] instead of the error, which only says
  /// that the connection was closed.
  Future<T> send<T>(Future<T> Function() request) async {
    if (isCutOff) throw const AccountChanged();
    try {
      return await request();
    } catch (_) {
      if (isCutOff) throw const AccountChanged();
      rethrow;
    }
  }

  /// Runs [write], which changes a store of the work's own Account, also
  /// while another Account is active. Returns false without running it once
  /// the Account is signed out.
  ///
  /// Holds [accountDataLock], as sign-out does while it clears the Account's
  /// data, so nothing written here outlives the Account. That is the lock of
  /// [appDataLocksProvider]: only for stores the background run does not
  /// write, so never for the upload queue, staged files or Watched Folders.
  Future<bool> writeLocal(Future<void> Function() write) async {
    final id = accountId;
    if (id == null) return false;
    final guard = AccountDataGuard(
      accountId: id,
      locks: _locks,
      signedIn: () async => account != null,
    );
    try {
      await guard.write(write);
      return true;
    } on AccountSignedOut {
      return false;
    }
  }
}
