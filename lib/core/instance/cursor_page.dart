/// One page of a cursor-paged list from the Instance (for example
/// `GET /api/documents`).
class CursorPage<T> {
  const CursorPage({required this.items, this.nextCursor});

  final List<T> items;

  /// Opaque token for the next page; null on the last page. Pass it back
  /// unchanged, never parse it.
  final String? nextCursor;

  bool get isLast => nextCursor == null;
}
