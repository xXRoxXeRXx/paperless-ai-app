import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/upload/data/upload_history.dart';
import 'package:paperless_ai/features/upload/data/upload_item.dart';

UploadItem _item(String id, int day, UploadPhase phase) => UploadItem(
  id: id,
  fileName: '$id.pdf',
  createdAt: DateTime(2026, 1, day),
  phase: phase,
);

void main() {
  test('keeps the newest completed items, in their order', () {
    final items = [
      _item('new', 3, const StoredPhase(3)),
      _item('old', 1, const StoredPhase(1)),
      _item('middle', 2, const StoredPhase(2)),
    ];

    expect(trimUploadHistory(items, max: 2).map((i) => i.id), [
      'new',
      'middle',
    ]);
    expect(trimUploadHistory(items, max: 3), items);
  });

  test('never drops active or problem items', () {
    final items = [
      _item('failed', 1, const SendFailedPhase()),
      _item('rejected', 1, const RejectedPhase(null)),
      _item('done', 2, const StoredPhase(1)),
    ];

    expect(trimUploadHistory(items, max: 0).map((i) => i.id), [
      'failed',
      'rejected',
    ]);
  });
}
