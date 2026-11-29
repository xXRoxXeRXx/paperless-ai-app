/// One page of a cursor-paged list from the Instance (for example
/// `GET /api/documents`).
class CursorPage<T> {
  const CursorPage({required this.items, this.nextCursor, this.count});

  final List<T> items;

  /// Opaque token for the next page; null on the last page. Pass it back
  /// unchanged, never parse it.
  final String? nextCursor;

  /// Total matching items reported by the Instance, when included.
  final int? count;

  bool get isLast => nextCursor == null;
}
