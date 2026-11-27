import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current time, for whatever shows the date or depends on the time
/// of day. Tests override it to pin both.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);
