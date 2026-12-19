import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../storage/serial_queue.dart';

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

  /// Saves [file] through the system "Save as" dialog, under its name
  /// reduced to a plain file name. True when saved, false when the user
  /// cancelled; throws when saving failed or the name is not usable.
  Future<bool> save(SharedFile file);

  /// Allocates a staging file inside the isolated temporary folder for
  /// streaming a download (such as a multi-Document ZIP) to disk.
  Future<File> createTempFile(String name);

  /// Saves a streamed [file] on disk through the system "Save as" dialog,
  /// deleting the temporary [file] once done (whether saved, cancelled, or
  /// failed). Where the platform cannot save from a stream, the file is
  /// read into memory first; a file larger than that allows throws
  /// [SaveTooLargeError] before the dialog opens.
  Future<bool> saveFile(
    File file, {
    required String name,
    required String mimeType,
  });

  /// Deletes any handed-over files kept on the device.
  Future<void> clear();
}

/// Thrown by [ShareService.saveFile] for a file too large to save on this
/// platform.
class SaveTooLargeError implements Exception {
  const SaveTooLargeError(this.length);

  /// The file's size in bytes.
  final int length;

  @override
  String toString() => 'SaveTooLargeError($length bytes)';
}

typedef SaveFilePicker = Future<bool> Function({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
});

typedef SaveStreamPicker = Future<bool> Function({
  required String fileName,
  required Stream<Uint8List> data,
  required String mimeType,
});

/// [ShareService] with the platform share sheet and file opener. The file
/// is written to an isolated sub-folder of the platform cache directory
/// first; each hand-over replaces the previous file and [clear] removes it.
class DeviceShareService implements ShareService {
  DeviceShareService({
    required this._directory,
    @visibleForTesting SaveFilePicker? savePicker,
    @visibleForTesting SaveStreamPicker? saveStreamPicker,
    @visibleForTesting this.maxInMemorySaveBytes = defaultMaxInMemorySaveBytes,
  }) : _savePicker = savePicker ?? _defaultSavePicker,
       _saveStreamPicker = saveStreamPicker,
       _platformStreamPicker = savePicker == null && saveStreamPicker == null;

  /// The largest file [saveFile] reads into memory where the platform
  /// cannot save from a stream (iOS): the platform channel copies the bytes
  /// once more, so a larger file risks the app being ended.
  static const defaultMaxInMemorySaveBytes = 256 * 1024 * 1024;

  final Future<Directory> Function() _directory;
  final SaveFilePicker _savePicker;
  final SaveStreamPicker? _saveStreamPicker;
  final int maxInMemorySaveBytes;

  /// Whether to save from a stream with the platform's picker where it
  /// supports that; false when the tests hand in their pickers.
  final bool _platformStreamPicker;

  SaveStreamPicker? get _streamPicker =>
      _saveStreamPicker ??
      (_platformStreamPicker && FilePicker.supportsSaveFileFromStream
          ? _defaultStreamPicker
          : null);

  static Future<bool> _defaultStreamPicker({
    required String fileName,
    required Stream<Uint8List> data,
    required String mimeType,
  }) async {
    final uri = await FilePicker.saveFileFromStream(
      fileName: fileName,
      data: data,
      mimeType: mimeType,
    );
    return uri != null;
  }

  static Future<bool> _defaultSavePicker({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
    return uri != null;
  }

  /// Runs every directory operation after the previous one, so a [write]
  /// and a [clear] never race.
  final _queue = SerialQueue();

  static String _sanitizeFileName(String raw) {
    final name = raw
        .split(RegExp(r'[\\/]'))
        .where((part) => part.isNotEmpty)
        .lastOrNull
        ?.replaceAll(RegExp(r'[:*?"<>|\x00-\x1F]'), '_')
        .trim();
    if (name == null || name.isEmpty || RegExp(r'^\.+$').hasMatch(name)) {
      throw FileSystemException('Invalid file name', raw);
    }
    return name;
  }

  Future<File> _prepareTarget(
    String rawName, {
    required bool resetFiles,
    String? subDir,
  }) async {
    final name = _sanitizeFileName(rawName);
    final base = await _directory();
    final directory = subDir == null
        ? base
        : Directory('${base.path}${Platform.pathSeparator}$subDir');
    if (resetFiles && await directory.exists()) {
      await for (final entity in directory.list()) {
        if (entity is File) await entity.delete();
      }
    }
    await directory.create(recursive: true);
    final root = await directory.resolveSymbolicLinks();
    final out = File('$root${Platform.pathSeparator}$name');
    final parent = await out.parent.resolveSymbolicLinks();
    if (parent != root ||
        !out.absolute.path.startsWith('$root${Platform.pathSeparator}')) {
      throw FileSystemException('File name leaves the shared folder', rawName);
    }
    return out;
  }

  /// Writes [file] into the shared folder, replacing its previous content.
  /// The name is reduced to a plain file name, and the target must stay
  /// inside the folder; throws a [FileSystemException] otherwise.
  @visibleForTesting
  Future<File> write(SharedFile file) => _queue.run(() async {
    final out = await _prepareTarget(file.name, resetFiles: true);
    await out.writeAsBytes(file.bytes, flush: true);
    return out;
  });

  @override
  Future<File> createTempFile(String name) => _queue.run(
    () => _prepareTarget(name, resetFiles: false, subDir: 'downloads'),
  );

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
  Future<bool> save(SharedFile file) async => _savePicker(
    fileName: _sanitizeFileName(file.name),
    bytes: file.bytes,
    mimeType: file.mimeType,
  );

  @override
  Future<bool> saveFile(
    File file, {
    required String name,
    required String mimeType,
  }) async {
    try {
      final safeName = _sanitizeFileName(name);
      final streamPicker = _streamPicker;
      if (streamPicker != null) {
        return await streamPicker(
          fileName: safeName,
          data: file.openRead().map(
            (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
          ),
          mimeType: mimeType,
        );
      }
      final length = await file.length();
      if (length > maxInMemorySaveBytes) throw SaveTooLargeError(length);
      final bytes = await file.readAsBytes();
      return await _savePicker(
        fileName: safeName,
        bytes: bytes,
        mimeType: mimeType,
      );
    } finally {
      await _queue.run(() async {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      });
    }
  }

  @override
  Future<void> clear() => _queue.run(() async {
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
