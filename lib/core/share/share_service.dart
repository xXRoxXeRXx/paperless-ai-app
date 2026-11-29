import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// A file the app hands to the system: to share it or open it elsewhere.
class SharedFile {
  const SharedFile({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });

  final Uint8List bytes;

  /// File name with extension, for example `Invoice.pdf`.
  final String name;
  final String mimeType;
}

/// Hands files and text to other apps (device seam): the system share
/// sheet and "open in another app".
abstract interface class ShareService {
  /// Opens the share sheet for [file].
  Future<void> share(SharedFile file);

  /// Opens the share sheet for the plain [text].
  Future<void> shareText(String text);

  /// Opens [file] in another app. False when no installed app can open
  /// it; throws when handing it over failed otherwise.
  Future<bool> openInOtherApp(SharedFile file);

  /// Saves [file] through the system "Save as" dialog. True when saved,
  /// false when the user cancelled; throws when saving failed.
  Future<bool> save(SharedFile file);

  /// Deletes any handed-over files kept on the device.
  Future<void> clear();
}

/// [ShareService] with the platform share sheet and file opener. The file
/// is written to an isolated sub-folder of the platform cache directory
/// first; each hand-over replaces the previous file and [clear] removes it.
class DeviceShareService implements ShareService {
  DeviceShareService({required this._directory});

  final Future<Directory> Function() _directory;

  /// Runs every directory operation after the previous one, so a [write]
  /// and a [clear] never race.
  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Writes [file] into the shared folder, replacing its previous content.
  /// The name is reduced to a plain file name, and the target must stay
  /// inside the folder; throws a [FileSystemException] otherwise.
  @visibleForTesting
  Future<File> write(SharedFile file) => _serial(() async {
    final name = file.name
        .split(RegExp(r'[\\/]'))
        .where((part) => part.isNotEmpty)
        .lastOrNull
        ?.replaceAll(RegExp(r'[:*?"<>|\x00-\x1F]'), '_')
        .trim();
    if (name == null || name.isEmpty || RegExp(r'^\.+$').hasMatch(name)) {
      throw FileSystemException('Invalid file name', file.name);
    }
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
    await directory.create(recursive: true);
    final root = await directory.resolveSymbolicLinks();
    final out = File('$root${Platform.pathSeparator}$name');
    final parent = await out.parent.resolveSymbolicLinks();
    if (parent != root ||
        !out.absolute.path.startsWith('$root${Platform.pathSeparator}')) {
      throw FileSystemException(
        'File name leaves the shared folder',
        file.name,
      );
    }
    await out.writeAsBytes(file.bytes, flush: true);
    return out;
  });

  @override
  Future<void> share(SharedFile file) async {
    final written = await write(file);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(written.path, mimeType: file.mimeType, name: file.name)],
      ),
    );
  }

  @override
  Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Future<bool> openInOtherApp(SharedFile file) async {
    final written = await write(file);
    final result = await OpenFilex.open(written.path, type: file.mimeType);
    return switch (result.type) {
      ResultType.done => true,
      ResultType.noAppToOpen => false,
      _ => throw FileSystemException(result.message, written.path),
    };
  }

  @override
  Future<bool> save(SharedFile file) async {
    final uri = await FilePicker.saveFile(
      fileName: file.name,
      bytes: file.bytes,
      mimeType: file.mimeType,
    );
    return uri != null;
  }

  @override
  Future<void> clear() => _serial(() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
}

/// The app's [ShareService]. Override in tests with a fake.
final shareServiceProvider = Provider<ShareService>(
  (ref) => DeviceShareService(
    directory: () async {
      final base = await getApplicationCacheDirectory();
      return Directory('${base.path}${Platform.pathSeparator}shared');
    },
  ),
);
