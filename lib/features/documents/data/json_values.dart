import 'dart:ui' show Color;

// Lenient readers for single JSON values, shared by the Paperless-AI and
// Paperless-ngx mappers.

/// [value] when it is an int; null for anything else.
int? jsonInt(Object? value) => value is int ? value : null;

/// [value] when it is a String; null for anything else.
String? jsonString(Object? value) => value is String ? value : null;

/// A CSS colour such as `#a6cee3`, fully opaque; null for anything else.
Color? jsonColor(Object? value) {
  final hex = RegExp(r'^#([0-9a-fA-F]{6})$')
      .firstMatch(value is String ? value : '');
  if (hex == null) return null;
  return Color(0xFF000000 | int.parse(hex.group(1)!, radix: 16));
}
