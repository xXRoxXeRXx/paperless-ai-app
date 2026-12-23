import 'upload_item.dart';

/// [items] with at most [max] completed ones, the newest; active and
/// problem items are never dropped.
List<UploadItem> trimUploadHistory(List<UploadItem> items, {required int max}) {
  final completed = [
    for (final item in items)
      if (item.isCompleted) item,
  ];
  if (completed.length <= max) return items;
  completed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final keptIds = {for (final item in completed.take(max)) item.id};
  return [
    for (final item in items)
      if (!item.isCompleted || keptIds.contains(item.id)) item,
  ];
}
