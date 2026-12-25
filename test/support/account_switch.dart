import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';

import 'fake_account_stores.dart';
import 'fake_credential_store.dart';
import 'fake_instance.dart';
import 'test_container.dart';

/// What a request still running at an Account switch ends with, as the
/// switch closes its connection.
DioException closedConnection() => DioException.connectionError(
  requestOptions: RequestOptions(),
  reason: 'Connection closed before full header was received',
  error: const HttpException('Connection closed'),
);

/// A device with the two Accounts of [twoAccountsStore], Anna's active, for
/// tests that switch while a request to [instance] runs. Both see the same
/// fake Instance, so the same id exists in both.
class AccountSwitchTest {
  AccountSwitchTest._(this.instance, this.stores, this.container);

  final FakeInstance instance;
  final FakeAccountStores stores;
  final ProviderContainer container;

  /// Connects as Anna.
  static Future<AccountSwitchTest> start(FakeInstance instance) async {
    instance
      ..keys[FakeInstance.validKey] = const FakeApiKey(username: 'anna')
      ..keys[fakeBobApiKey] = const FakeApiKey(username: 'bob');
    final stores = FakeAccountStores();
    final container = testContainer(
      instance: instance,
      store: twoAccountsStore(),
      accountStores: stores,
    );
    await container.read(connectionControllerProvider.future);
    // The app always shows something that follows the connection.
    container.listen(instanceConnectionProvider, (_, _) {});
    return AccountSwitchTest._(instance, stores, container);
  }

  /// Keeps [provider] alive, as a screen showing it does.
  void show(ProviderListenable<Object?> provider) =>
      container.listen(provider, (_, _) {});

  /// Holds the answer to the next [method] request to [path]. Later ones
  /// pass: the other Account checks its permissions on the same paths.
  Completer<void> hold(String method, String path) {
    final answer = Completer<void>();
    var held = false;
    instance.holdRequest = (r) {
      if (held || r.method != method || r.uri.path != path) return null;
      held = true;
      return answer.future;
    };
    return answer;
  }

  Future<void> switchTo(String id) async {
    await container
        .read(connectionControllerProvider.notifier)
        .switchAccount(id);
    await settle();
  }

  /// Waits until everything shown has loaded.
  Future<void> settle() async {
    int before;
    do {
      before = instance.requests.length;
      for (var i = 0; i < 5; i++) {
        await pumpEventQueue();
      }
    } while (instance.requests.length > before);
  }

  Future<void> signOut() async {
    await container.read(connectionControllerProvider.notifier).disconnect();
    await pumpEventQueue();
  }

  /// Runs [answer] and expects that nothing is loaded again after it, as
  /// refreshing a view of the other Account would.
  Future<void> expectNothingLoaded(Future<void> Function() answer) async {
    final before = instance.requests.length;
    await answer();
    await settle();
    expect([
      for (final r in instance.requests.skip(before)) '${r.method} ${r.uri}',
    ], isEmpty);
  }
}
