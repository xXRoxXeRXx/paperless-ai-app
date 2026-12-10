import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads a provider that loads from the current connection past the value
/// it still holds of the previous connection.
extension OfCurrentConnection<T> on AsyncValue<T> {
  /// The value, but null while the provider loads again because what it
  /// watches changed, such as on switching to another Account: the value
  /// it keeps meanwhile may belong to the Account switched from, whose ids
  /// mean other things. A refresh on the same connection keeps the value.
  T? get currentValue => isReloading ? null : value;
}
