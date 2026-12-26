import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _kotlin(String name) => File(
  'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai/$name.kt',
).readAsStringSync();

/// The Dart and Kotlin halves of the file picker integration meet only in
/// names; a typo would show on a device alone.
void main() {
  test('the engine starts an entry point that is compiled in', () {
    const path =
        'features/documents_provider/background/documents_provider_callback.dart';
    final engine = _kotlin('ArchiveEngine');
    expect(engine, contains('"package:paperless_ai/$path"'));
    expect(engine, contains('ENTRY_POINT = "documentsProviderMain"'));
    expect(
      File('lib/$path').readAsStringSync(),
      contains(
        "@pragma('vm:entry-point')\nFuture<void> documentsProviderMain()",
      ),
    );
    expect(
      File('lib/main.dart').readAsStringSync(),
      contains("export '$path'"),
    );
  });

  test('both halves use the same channels and methods', () {
    final channel = File(
      'lib/features/documents_provider/background/archive_channel.dart',
    ).readAsStringSync();
    expect(
      channel,
      contains("MethodChannel('paperless_ai/documents_provider')"),
    );
    expect(
      _kotlin('ArchiveEngine'),
      contains('"paperless_ai/documents_provider"'),
    );
    expect(
      _kotlin('ArchiveProviderState'),
      contains('"paperless_ai/documents_provider_roots"'),
    );
    final kotlin =
        _kotlin('ArchiveDocumentsProvider') + _kotlin('ArchiveWrites');
    final methods = RegExp(r"case '(\w+)':").allMatches(channel);
    expect(methods, hasLength(13));
    for (final method in methods) {
      expect(kotlin, contains('"${method.group(1)}"'));
    }
    expect(_kotlin('MainActivity'), contains('ArchiveProviderState.register('));
  });
}
