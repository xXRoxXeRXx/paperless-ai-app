/// Runs asynchronous operations one after another in submission order so
/// concurrent callers cannot race on shared files or state.
///
/// An error in one operation is delivered to its caller without stalling
/// later operations in the queue.
class SerialQueue {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
