import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/background/app_locks.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/upload/account_data_guard.dart';

import '../../support/fake_account_stores.dart';
import '../../support/fake_credential_store.dart';
import '../../support/fake_instance.dart';
import '../../support/test_container.dart';

final _start = Provider<AccountWork Function()>(
  (ref) =>
      () => AccountWork.start(ref),
);

void main() {
  late FakeAccountStores stores;
  late InProcessAppLocks locks;
  late ProviderContainer container;

  Future<AccountWork> started({bool connected = true}) async {
    stores = FakeAccountStores();
    locks = InProcessAppLocks();
    container = testContainer(
      instance: FakeInstance(
        keys: {
          FakeInstance.validKey: const FakeApiKey(username: 'anna'),
          fakeBobApiKey: const FakeApiKey(username: 'bob'),
        },
      ),
      store: connected ? twoAccountsStore() : null,
      accountStores: stores,
      locks: locks,
    );
    await container.read(connectionControllerProvider.future);
    // The app always shows something that follows the connection.
    container.listen(instanceConnectionProvider, (_, _) {});
    return container.read(_start)();
  }

  Future<void> switchTo(String id) =>
      container.read(connectionControllerProvider.notifier).switchAccount(id);

  Future<void> signOut() =>
      container.read(connectionControllerProvider.notifier).disconnect();

  Future<bool> writeChat(AccountWork work) =>
      work.writeLocal(() => stores.historyOf('a1').write('chat', '{}'));

  test('reads, sends and writes while nothing changes', () async {
    final work = await started();

    expect(work.accountId, 'a1');
    expect(work.isActive, isTrue);
    expect(work.isCutOff, isFalse);
    expect(work.account?.username, 'anna');
    expect(work.read(chatHistoryStoreProvider), same(stores.historyOf('a1')));
    expect(await work.send(() async => 1), 1);
    await expectLater(
      work.send<void>(() async => throw StateError('refused')),
      throwsStateError,
    );
    expect(await writeChat(work), isTrue);
    expect(stores.historyOf('a1').records, contains('chat'));
  });

  test('after switching away it is cut off, but still writes to its own '
      'Account', () async {
    final work = await started();

    await switchTo('b2');

    expect(work.isActive, isFalse);
    expect(work.isCutOff, isTrue);
    expect(work.account?.username, 'anna');
    expect(
      () => work.read(chatHistoryStoreProvider),
      throwsA(isA<AccountChanged>()),
    );
    var sent = false;
    await expectLater(
      work.send(() async => sent = true),
      throwsA(isA<AccountChanged>()),
    );
    expect(sent, isFalse);
    expect(await writeChat(work), isTrue);
    expect(stores.historyOf('a1').records, contains('chat'));
    expect(stores.historyOf('b2').records, isEmpty);
  });

  test('a request that fails because of the switch is cut off, not failed; '
      'an answer that still came counts', () async {
    final work = await started();
    final failing = Completer<int>();
    final answered = Completer<int>();
    final failure = expectLater(
      work.send(() => failing.future),
      throwsA(isA<AccountChanged>()),
    );
    final answer = work.send(() => answered.future);

    await switchTo('b2');
    failing.completeError(StateError('closed'));
    answered.complete(1);

    await failure;
    expect(await answer, 1);
  });

  test('after switching away and back it is active again, but stays cut '
      'off', () async {
    final work = await started();

    await switchTo('b2');
    await pumpEventQueue();
    await switchTo('a1');

    expect(work.isActive, isTrue);
    expect(work.isCutOff, isTrue);
    expect(
      () => work.read(chatHistoryStoreProvider),
      throwsA(isA<AccountChanged>()),
    );
  });

  test('after signing out it writes nothing', () async {
    final work = await started();

    await signOut();

    expect(work.isActive, isFalse);
    expect(work.isCutOff, isTrue);
    expect(work.account, isNull);
    expect(await writeChat(work), isFalse);
    expect(stores.historyOf('a1').records, isEmpty);
  });

  test('signing out waits for a write that runs and deletes what it '
      'wrote', () async {
    final work = await started();
    final gate = Completer<void>();
    final writing = work.writeLocal(() async {
      await gate.future;
      await stores.historyOf('a1').write('chat', '{}');
      await stores.cacheOf('a1').write('file', Uint8List(1));
    });

    final signingOut = signOut();
    await pumpEventQueue();
    expect(stores.historyOf('a1').clears, 0);
    expect(stores.cacheOf('a1').clears, 0);
    gate.complete();
    await Future.wait([writing, signingOut]);

    expect(stores.historyOf('a1').records, isEmpty);
    expect(stores.cacheOf('a1').entries, isEmpty);
  });

  test('a write that waits for another one is dropped once the Account is '
      'signed out', () async {
    final work = await started();
    final gate = Completer<void>();
    final first = work.writeLocal(() => gate.future);
    // Sign-out takes the Account off the device while this one waits.
    final signingOut = signOut();
    await pumpEventQueue();
    final second = writeChat(work);
    gate.complete();
    await Future.wait([first, signingOut]);

    expect(await second, isFalse);
    expect(stores.historyOf('a1').records, isEmpty);
  });

  test('neither a write nor signing out keeps the data of the app waiting '
      'for a background run', () async {
    final work = await started();
    final background = Completer<void>();
    final staging = locks.hold(accountDataLock('a1'), () => background.future);

    expect(await writeChat(work), isTrue);
    await stores.cacheOf('a1').write('file', Uint8List(1));
    final signingOut = signOut();
    await pumpEventQueue();

    expect(stores.historyOf('a1').records, isEmpty);
    expect(stores.cacheOf('a1').entries, isEmpty);
    // What the run writes is deleted once it is done.
    expect(stores.uploadStagingOf('a1').clears, 0);
    background.complete();
    await Future.wait([staging, signingOut]);
    expect(stores.uploadStagingOf('a1').clears, 1);
  });

  test('without a connection it is never active and writes nothing', () async {
    final work = await started(connected: false);

    expect(work.accountId, isNull);
    expect(work.isActive, isFalse);
    expect(work.isCutOff, isFalse);
    expect(work.read(instanceConnectionProvider), isNull);
    expect(await work.writeLocal(() async => fail('written')), isFalse);
  });
}
