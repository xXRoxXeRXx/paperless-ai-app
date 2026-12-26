import 'dart:math';

final _random = Random.secure();

/// A new random file name: lower-case hex, 32 characters.
String randomName() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();
