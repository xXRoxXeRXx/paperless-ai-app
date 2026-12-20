import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/upload_library_store.dart';

import '../../support/fake_preference_store.dart';

void main() {
  const company = UploadLibrary(id: 2, name: 'Company');
  const home = UploadLibrary(id: 1, name: 'Home');

  test('none is kept by default: the Instance default Library', () async {
    expect(await UploadLibraryStore(FakePreferenceStore()).read(), isNull);
  });

  test('keeps the chosen Library with its name', () async {
    final store = UploadLibraryStore(FakePreferenceStore());

    await store.write(company);

    expect(await store.read(), company);
  });

  test('each Account keeps its own upload Library', () async {
    final preferences = FakePreferenceStore();
    final first = UploadLibraryStore(preferences, accountId: 'a1');
    final second = UploadLibraryStore(preferences, accountId: 'a2');

    await first.write(company);
    await second.write(home);

    expect(await first.read(), company);
    expect(await second.read(), home);
    expect(first.key, isNot(second.key));
  });

  test('choosing the Instance default and clearing remove it', () async {
    final preferences = FakePreferenceStore();
    final store = UploadLibraryStore(preferences);

    await store.write(company);
    await store.write(null);
    expect(await store.read(), isNull);

    await store.write(company);
    await store.clear();
    expect(await preferences.getString(store.key), isNull);
  });

  test('what cannot be read is the Instance default Library', () async {
    final preferences = FakePreferenceStore();
    final store = UploadLibraryStore(preferences);

    await preferences.setString(store.key, '{not json');
    expect(await store.read(), isNull);

    await preferences.setString(store.key, '{"id":"2"}');
    expect(await store.read(), isNull);
  });
}
