import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Makes the ids of new files in the upload queue: the local id of an
/// item and the idempotency key every attempt to send it carries.
class UploadIds {
  UploadIds(this._random);

  final Random _random;

  /// A new local item id, also the staged file's name.
  String newItemId() => _randomHex(12);

  /// A new idempotency key.
  String newIdempotencyKey() => _randomHex(16);

  String _randomHex(int bytes) => [
    for (var i = 0; i < bytes; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// The ids of new files in the upload queue, from a secure random source.
/// Tests override it to know the ids.
final uploadIdsProvider = Provider<UploadIds>(
  (ref) => UploadIds(Random.secure()),
);
