import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _kotlin =
    'packages/paperless_device/android/src/main/kotlin/io/github/'
    'xxroxxerxx/paperless_device';

void main() {
  test('Android reads Watched Folders through the Storage Access Framework '
      'with a persisted read permission, never all files', () {
    final channel = File('$_kotlin/FolderAccessChannel.kt').readAsStringSync();
    final plugin = File('$_kotlin/PaperlessDevicePlugin.kt').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(channel, contains('"paperless_ai/folder_access"'));
    for (final method in [
      'pick',
      'isAccessible',
      'list',
      'open',
      'read',
      'close',
      'release',
    ]) {
      expect(channel, contains('"$method" ->'));
    }
    expect(channel, contains('Intent.ACTION_OPEN_DOCUMENT_TREE'));
    expect(channel, contains('takePersistableUriPermission'));
    // "Grant folder access again" opens the picker at the folder.
    expect(channel, contains('DocumentsContract.EXTRA_INITIAL_URI'));
    expect(channel, contains('Intent.FLAG_GRANT_READ_URI_PERMISSION'));
    expect(channel, isNot(contains('FLAG_GRANT_WRITE_URI_PERMISSION')));
    expect(channel, isNot(contains('DocumentsContract.deleteDocument')));
    expect(channel, isNot(contains('DocumentsContract.moveDocument')));
    expect(plugin, contains('FolderAccessChannel(context)'));
    expect(plugin, contains('binding.addActivityResultListener(it)'));
    expect(manifest, isNot(contains('MANAGE_EXTERNAL_STORAGE')));
  });
}
