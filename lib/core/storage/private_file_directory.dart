import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'backup_exclusion.dart';
import 'serial_queue.dart';

/// A directory in the app's private storage that holds the files of one
/// store, kept out of device backups.
///
/// Every operation goes through [run], one after another, so concurrent
/// callers never race on the files. Writes are atomic: a crash never leaves
/// half a file behind.
class PrivateFileDirectory {
  PrivateFileDirectory(
    Future<Directory> Function() directory, {
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _files = PrivateFiles._(
         directory,
         excludeFromBackup ?? excludeDirectoryFromBackup,
       );

  final PrivateFiles _files;
  final _queue = SerialQueue();

  /// Runs [operation] on the files after every operation submitted before.
  /// An error is delivered to this caller without stalling later ones.
  ///
  /// Never call [run] from inside [operation]: it would wait for itself.
  /// Do all the work of one operation through the [PrivateFiles] given.
  Future<T> run<T>(Future<T> Function(PrivateFiles files) operation) =>
      _queue.run(() => operation(_files));
}

/// The files of a [PrivateFileDirectory], only handed out inside
/// [PrivateFileDirectory.run].
class PrivateFiles {
  PrivateFiles._(this._directory, this._excludeFromBackup);

  final Future<Directory> Function() _directory;
  final Future<void> Function(Directory directory) _excludeFromBackup;

  /// The file [name] in the directory; it may not exist.
  Future<File> file(String name) async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$name');

  /// The files whose name ends with [suffix]; none while the directory is
  /// missing.
  Future<List<File>> list({String suffix = ''}) async {
    final directory = await _directory();
    if (!await directory.exists()) return const [];
    return [
      await for (final entry in directory.list())
        if (entry is File && entry.path.endsWith(suffix)) entry,
    ];
  }

  /// The contents of [name] as text; null when it is missing or unreadable.
  /// Bytes that are no UTF-8 read as replacement characters, so one damaged
  /// file never stops the store that reads it.
  Future<String?> readString(String name) async {
    final bytes = await readBytes(name);
    return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
  }

  /// The contents of [name]; null when it is missing or unreadable.
  Future<Uint8List?> readBytes(String name) async {
    try {
      return await (await file(name)).readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  /// Replaces [name] with [contents] atomically.
  Future<void> writeString(String name, String contents) =>
      writeBytes(name, utf8.encode(contents));

  /// Appends [contents] to [name], creating the file and its directory if
  /// needed.
  Future<void> appendString(String name, String contents) async {
    final target = await file(name);
    await _prepare(target.parent);
    await target.writeAsString(contents, mode: FileMode.append);
  }

  /// Replaces [name] with [bytes] atomically.
  Future<void> writeBytes(String name, List<int> bytes) =>
      writeStream(name, Stream.value(bytes));

  /// Replaces [name] with the bytes of [source] atomically and returns how
  /// many there were. When [source] fails, the earlier file stays.
  Future<int> writeStream(String name, Stream<List<int>> source) async {
    final target = await file(name);
    await _prepare(target.parent);
    final pending = File('${target.path}.tmp');
    final sink = pending.openWrite();
    var written = 0;
    try {
      await for (final chunk in source) {
        sink.add(chunk);
        written += chunk.length;
      }
      await sink.flush();
      await sink.close();
      await pending.rename(target.path);
      return written;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      try {
        if (await pending.exists()) await pending.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Deletes [name]; nothing happens when it is missing.
  Future<void> delete(String name) async {
    final target = await file(name);
    if (await target.exists()) await target.delete();
  }

  /// Deletes the directory with every file in it.
  Future<void> clear() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  /// Creates [directory] and keeps it out of backups. Before every write,
  /// because [clear] deletes the directory and the exclusion with it.
  Future<void> _prepare(Directory directory) async {
    await directory.create(recursive: true);
    try {
      await _excludeFromBackup(directory);
    } on PlatformException {
      // The exclusion is best-effort: losing the user's data would be
      // worse than a backup that holds it. Android needs no exclusion.
    } on MissingPluginException {
      // As above, for a platform without the backup channel.
    }
  }
}
