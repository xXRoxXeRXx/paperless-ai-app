import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/pending_upload_store.dart';

import '../../support/fake_preference_store.dart';

void main() {
  test('round-trips pending uploads through PreferenceStore', () async {
    final preferences = FakePreferenceStore();
    final store = PendingUploadStore(preferences);
    const uploads = [
      PendingUpload(documentId: 1000, fileName: 'Letter.pdf'),
      PendingUpload(documentId: 1001, fileName: 'Invoice.pdf'),
    ];

    expect(await store.read(), isEmpty);

    await store.write(uploads);

    expect(await store.read(), uploads);
  });

  test('writing an empty list removes the stored key', () async {
    final preferences = FakePreferenceStore();
    final store = PendingUploadStore(preferences);
    await store.write(const [
      PendingUpload(documentId: 1000, fileName: 'Letter.pdf'),
    ]);

    await store.write(const []);

    expect(await store.read(), isEmpty);
    expect(preferences.values.containsKey(PendingUploadStore.key), isFalse);
  });

  test('returns empty list on corrupt or non-list stored data', () async {
    final preferences = FakePreferenceStore();
    final store = PendingUploadStore(preferences);

    await preferences.setString(PendingUploadStore.key, '{not valid json');
    expect(await store.read(), isEmpty);

    await preferences.setString(PendingUploadStore.key, '{"id": 1}');
    expect(await store.read(), isEmpty);

    await preferences.setString(
      PendingUploadStore.key,
      '[{"id": 42, "name": "Valid.pdf"}, {"id": "bad"}, 123]',
    );
    expect(await store.read(), const [
      PendingUpload(documentId: 42, fileName: 'Valid.pdf'),
    ]);
  });
}
