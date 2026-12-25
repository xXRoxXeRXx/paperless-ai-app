import 'dart:io';

import 'package:paperless_ai/core/background/app_locks.dart';

/// The error of a lock that cannot be created on a full device.
const lockUnavailable = AppLockUnavailable(
  FileSystemException(
    'Cannot create file',
    '',
    OSError('No space left on device', 28),
  ),
);

/// [InProcessAppLocks] on a device whose storage the test fills.
class FakeAppLocks extends InProcessAppLocks {
  /// While true, no lock can be created.
  bool full = false;

  @override
  Future<T> hold<T>(String name, Future<T> Function() action) async {
    if (full) throw lockUnavailable;
    return super.hold(name, action);
  }

  @override
  Future<AppLockLease?> tryHold(String name) async =>
      full ? null : await super.tryHold(name);
}
