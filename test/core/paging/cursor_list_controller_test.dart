import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/cursor_page.dart';
import 'package:paperless_ai/core/paging/cursor_list_controller.dart';

/// A list of ints whose pages arrive when the test completes them.
class _Numbers extends CursorListController<int> {
  _Numbers(this.requests);

  /// Every page asked for: its cursor and the completer the test answers.
  final List<(String?, Completer<CursorPage<int>>)> requests;

  @override
  Future<CursorListState<int>> build() => loadFirstPage();

  @override
  Future<CursorPage<int>> fetchPage(String? cursor) {
    final completer = Completer<CursorPage<int>>();
    requests.add((cursor, completer));
    return completer.future;
  }

  @override
  Object idOf(int item) => item;
}

void main() {
  late List<(String?, Completer<CursorPage<int>>)> requests;
  late ProviderContainer container;
  late AsyncNotifierProvider<_Numbers, CursorListState<int>> provider;

  setUp(() {
    requests = [];
    provider = AsyncNotifierProvider<_Numbers, CursorListState<int>>(
      () => _Numbers(requests),
    );
    container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
  });

  CursorListState<int> loaded() => container.read(provider).requireValue;
  _Numbers list() => container.read(provider.notifier);

  /// Answers request [index] with [items], followed by [next].
  Future<void> answer(int index, List<int> items, {String? next}) async {
    requests[index].$2.complete(CursorPage(items: items, nextCursor: next));
    await pumpEventQueue();
  }

  test('the first page is the list, without a cursor', () async {
    expect(requests.single.$1, isNull);

    await answer(0, [1, 2, 3], next: 'p2');

    expect(loaded().items, [1, 2, 3]);
    expect(loaded().hasMore, isTrue);
  });

  test('loading more appends the next page once, without duplicates, until the end', () async {
    await answer(0, [1, 2], next: 'p2');

    unawaited(list().loadMore());
    unawaited(list().loadMore());
    expect(loaded().isLoadingMore, isTrue);
    expect(requests.map((r) => r.$1), [null, 'p2']);

    await answer(1, [2, 3]);

    expect(loaded().items, [1, 2, 3]);
    expect(loaded().isLoadingMore, isFalse);
    expect(loaded().hasMore, isFalse);

    await list().loadMore();
    expect(requests, hasLength(2));
  });

  test('a failed page keeps the items and says why until the retry', () async {
    await answer(0, [1], next: 'p2');
    unawaited(list().loadMore());
    requests[1].$2.completeError(StateError('offline'));
    await pumpEventQueue();

    expect(loaded().items, [1]);
    expect(loaded().isLoadingMore, isFalse);
    expect(loaded().loadMoreError, isA<StateError>());
    expect(loaded().hasMore, isTrue);

    unawaited(list().loadMore());
    expect(loaded().loadMoreError, isNull);
    expect(requests.last.$1, 'p2');
  });

  test(
    'refreshing starts from the first page and keeps the items when it fails',
    () async {
      await answer(0, [1, 2], next: 'p2');

      unawaited(list().refresh());
      expect(loaded().items, [1, 2]);
      expect(requests.last.$1, isNull);
      await answer(1, [0, 1]);
      expect(loaded().items, [0, 1]);
      expect(loaded().hasMore, isFalse);

      unawaited(list().refresh());
      requests.last.$2.completeError(StateError('offline'));
      await pumpEventQueue();
      expect(loaded().items, [0, 1]);
      expect(loaded().refreshError, isA<StateError>());
    },
  );

  test('a page still loading when a refresh lands is dropped', () async {
    await answer(0, [1, 2], next: 'p2');
    unawaited(list().loadMore());
    unawaited(list().refresh());

    await answer(2, [5, 6], next: 'p2-new');
    await answer(1, [3, 4], next: 'p3');

    expect(loaded().items, [5, 6]);
    expect(loaded().nextCursor, 'p2-new');
    expect(loaded().isLoadingMore, isFalse);
  });

  test('a page loading more when a refresh starts is dropped too', () async {
    await answer(0, [1, 2], next: 'p2');
    unawaited(list().refresh());
    unawaited(list().loadMore());

    await answer(1, [5, 6], next: 'p2-new');
    await answer(2, [3, 4], next: 'p3');

    expect(loaded().items, [5, 6]);
    expect(loaded().nextCursor, 'p2-new');
  });

  test(
    'a failed refresh during loading more leaves the next page loadable',
    () async {
      await answer(0, [1, 2], next: 'p2');
      unawaited(list().loadMore());
      unawaited(list().refresh());
      requests[2].$2.completeError(StateError('offline'));
      await pumpEventQueue();
      await answer(1, [3]);

      expect(loaded().items, [1, 2]);
      expect(loaded().isLoadingMore, isFalse);
      unawaited(list().loadMore());
      expect(requests.last.$1, 'p2');
    },
  );

  test('a page loaded across a rebuild belongs to the old list', () async {
    await answer(0, [1, 2], next: 'p2');
    unawaited(list().loadMore());
    unawaited(list().refresh());
    container.invalidate(provider);
    await pumpEventQueue();

    await answer(3, [7, 8]);
    await answer(1, [3]);
    await answer(2, [4]);

    expect(loaded().items, [7, 8]);
  });

  test('removing an item while a page loads keeps it removed', () async {
    await answer(0, [1, 2, 3], next: 'p2');
    unawaited(list().loadMore());

    list().removeWhere((item) => item == 2);
    expect(loaded().items, [1, 3]);
    await answer(1, [4]);

    expect(loaded().items, [1, 3, 4]);
  });
}
