import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../connection/connection_controller.dart';
import '../credentials/account.dart';
import '../storage/private_file_directory.dart';
import 'upload_file.dart';

/// A file copied into the app's upload staging directory so it survives app
/// restarts and offline retries.
class StagedUploadFile {
  const StagedUploadFile({
    required this.path,
    required this.name,
    required this.mimeType,
    required this.length,
  });

  final String path;
  final String name;
  final String mimeType;
  final int length;
}

/// Copies queued upload files into durable app-owned storage and removes them
/// once they are no longer needed (device seam).
abstract interface class UploadStagingStore {
  /// Copies [file] into staging under [id] and returns its staged metadata.
  Future<StagedUploadFile> stage(String id, UploadFile file);

  /// Wraps a previously staged file for reading during an upload attempt.
  UploadFile openStaged(StagedUploadFile staged);

  /// True when the staged file at [path] still exists on disk.
  Future<bool> exists(String path);

  /// Deletes the staged file at [path]; nothing happens when it is absent.
  Future<void> delete(String path);

  /// Deletes every staged file.
  Future<void> clear();
}

/// Stores staged upload files under the app support directory, excluded from
/// iOS device backups.
class FileUploadStagingStore implements UploadStagingStore {
  FileUploadStagingStore({
    Future<Directory> Function()? directory,
    Future<void> Function(Directory directory)? excludeFromBackup,
  }) : _files = PrivateFileDirectory(
         directory ?? (() => uploadStagingDirectory(Account.legacyId)),
         excludeFromBackup: excludeFromBackup,
       );

  final PrivateFileDirectory _files;

  @override
  Future<StagedUploadFile> stage(String id, UploadFile file) =>
      _files.run((files) async {
        final written = await files.writeStream(id, file.openRead());
        return StagedUploadFile(
          path: (await files.file(id)).path,
          name: file.name,
          mimeType: file.mimeType,
          length: written,
        );
      });

  @override
  UploadFile openStaged(StagedUploadFile staged) {
    final file = File(staged.path);
    return UploadFile(
      name: staged.name,
      mimeType: staged.mimeType,
      length: staged.length,
      openRead: file.openRead,
    );
  }

  // Staged files are named by their full path, which the upload queue
  // keeps; the files still live in this store's directory.
  @override
  Future<bool> exists(String path) => _files.run((_) => File(path).exists());

  @override
  Future<void> delete(String path) => _files.run((_) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> clear() => _files.run((files) => files.clear());
}

/// The directory that holds the Account [accountId]'s staged upload files
/// until they are uploaded or cancelled.
Future<Directory> uploadStagingDirectory(String accountId) async {
  final base = await getApplicationSupportDirectory();
  final name = accountScoped('upload_staging', accountId);
  return Directory('${base.path}${Platform.pathSeparator}$name');
}

/// The upload staging store of the Account with the given id. Tests
/// override it with an in-memory or temp-dir implementation.
final uploadStagingStoreForAccountProvider =
    Provider.family<UploadStagingStore, String>(
      (ref, accountId) => FileUploadStagingStore(
        directory: () => uploadStagingDirectory(accountId),
      ),
    );

/// The upload staging store of the active Account.
final uploadStagingStoreProvider = Provider<UploadStagingStore>(
  (ref) => ref.watch(
    uploadStagingStoreForAccountProvider(ref.watch(activeAccountIdProvider)),
  ),
);
