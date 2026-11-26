import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/chat_history/chat_history_store.dart';

void main() {
  late Directory root;
  late FileChatHistoryStore store;
  late List<String> excluded;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('chat_history_test');
    addTearDown(() => root.delete(recursive: true));
    excluded = [];
    store = FileChatHistoryStore(
      directory: () async => Directory('${root.path}/chat_history'),
      excludeFromBackup: (directory) async {
        expect(await directory.exists(), isTrue);
        excluded.add(directory.path);
      },
    );
  });

  test('keeps the history directory out of device backups', () async {
    await store.write('archive-1', 'first');
    expect(excluded, ['${root.path}/chat_history']);

    // Clearing removes the directory and with it the exclusion, so the
    // directory written next must be excluded again.
    await store.clear();
    excluded.clear();
    await store.write('archive-2', 'second');
    expect(excluded, ['${root.path}/chat_history']);
  });

  test('starts empty before anything was written', () async {
    expect(await store.readAll(), isEmpty);
  });

  test('keeps one record per id, replacing earlier ones', () async {
    await store.write('archive-1', 'first');
    await store.write('document-4', 'lease');
    await store.write('archive-1', 'second');

    expect(await store.readAll(), unorderedEquals(['second', 'lease']));
  });

  test('deletes one record or all of them', () async {
    await store.write('archive-1', 'first');
    await store.write('document-4', 'lease');

    await store.delete('archive-1');
    await store.delete('archive-unknown');
    expect(await store.readAll(), ['lease']);

    await store.clear();
    expect(await store.readAll(), isEmpty);
    await store.clear();
  });
}
