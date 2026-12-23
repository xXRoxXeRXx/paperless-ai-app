import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/documents/data/json_values.dart';

void main() {
  test('jsonInt reads an int and nothing else', () {
    expect(jsonInt(7), 7);
    for (final other in [null, '7', 7.5, true]) {
      expect(jsonInt(other), isNull, reason: '$other');
    }
  });

  test('jsonString reads a String and nothing else', () {
    expect(jsonString('text'), 'text');
    expect(jsonString(''), '');
    for (final other in [null, 7, true]) {
      expect(jsonString(other), isNull, reason: '$other');
    }
  });

  test('jsonColor reads a six-digit hex colour as opaque', () {
    expect(jsonColor('#a6cee3'), const Color(0xFFA6CEE3));
    expect(jsonColor('#A6CEE3'), const Color(0xFFA6CEE3));
    for (final other in [null, 7, '', 'a6cee3', '#abc', '#a6cee3ff', 'red']) {
      expect(jsonColor(other), isNull, reason: '$other');
    }
  });
}
