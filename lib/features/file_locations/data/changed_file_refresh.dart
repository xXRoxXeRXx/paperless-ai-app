import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/app_cache.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/account.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../documents/data/document_binary_cache.dart';
import '../../documents/data/documents_repository.dart';

/// Replaces what the device keeps of the file of a Document that got a new
/// one through the Files app, also in an Account that is not active: the
/// extension cannot reach the app's cache and offline copies.
///
/// Completes once the old file and thumbnail are gone, so the views can load
/// again. The offline copy of a pinned Document is then read anew in the
/// background; when that fails, the pin stays without one.
final changedFileRefreshProvider =
    Provider<Future<void> Function(Account account, int documentId)>(
      (ref) =>
          (account, id) =>
              _ChangedFileRefresh(ref.container, account, id).run(),
    );

class _ChangedFileRefresh {
  _ChangedFileRefresh(this._container, this._account, this._id);

  final ProviderContainer _container;
  final Account _account;
  final int _id;

  late final AppCache _cache = _container.read(
    appCacheForAccountProvider(_account.id),
  );
  late final PinnedDocumentsStore _pinned = _container.read(
    pinnedDocumentsStoreForAccountProvider(_account.id),
  );
  late final AccountDataGuard _guard = AccountDataGuard(
    accountId: _account.id,
    locks: _container.read(appDataLocksProvider),
    signedIn: () async => switch (_container
        .read(connectionControllerProvider)
        .value) {
      Connected(:final accounts) => accounts.any((a) => a.id == _account.id),
      _ => false,
    },
  );

  Future<void> run() async {
    await _cache.removeDocumentBinaries(_id);
    if (await _save(dropOld: true)) unawaited(_readAgain());
  }

  /// False when the Document is not pinned. Reads the pin each time: the
  /// user may have unpinned meanwhile.
  Future<bool> _save({
    Uint8List? file,
    Uint8List? thumbnail,
    bool dropOld = false,
  }) => _guard.write(() async {
    final pin = (await _pinned.readAll())
        .where((p) => p.documentId == _id)
        .firstOrNull;
    if (pin == null) return false;
    if (dropOld) await _pinned.remove(_id);
    await _pinned.save(pin, fileBytes: file, thumbnailBytes: thumbnail);
    return true;
  });

  Future<void> _readAgain() async {
    final logger = _container.read(appLoggerProvider);
    InstanceConnection? connection;
    try {
      connection = _container
          .read(instanceClientFactoryProvider)
          .connect(_account.credentials);
      final documents = documentsRepositoryFor(
        connection,
        cache: _cache,
        pinned: _pinned,
      );
      if (!await _save(file: (await documents.file(_id)).bytes)) return;
      await _save(thumbnail: await documents.thumbnail(_id));
    } on AccountSignedOut {
      // Reading may have put the file back into the cache.
      await _cache.clear();
    } on Object catch (error) {
      await logger.warning(
        'file-locations',
        'Could not refresh the offline copy of a Document',
        detail: describeErrorForLog(error),
      );
    } finally {
      connection?.close();
    }
  }
}
