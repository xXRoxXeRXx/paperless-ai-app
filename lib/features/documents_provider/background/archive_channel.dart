import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../core/storage/random_name.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/archive_browser.dart';
import '../data/archive_entry_id.dart';

/// Answers what the `DocumentsProvider` (ArchiveDocumentsProvider.kt) asks
/// over the `paperless_ai/documents_provider` channel with an
/// [ArchiveBrowser].
///
/// Files are handed over by path: Dart writes them to [directory], Kotlin
/// opens and deletes them. A failure becomes a [PlatformException] with a
/// message for the user; its code tells what is gone (`not_found`) from
/// what failed (`failed`).
class ArchiveChannel {
  ArchiveChannel(
    this._browser, {
    required this._l10n,
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? _temporaryDirectory;

  static const channel = MethodChannel('paperless_ai/documents_provider');

  final ArchiveBrowser _browser;
  final AppLocalizations _l10n;
  final Future<Directory> Function() _directory;

  static Future<Directory> _temporaryDirectory() async => Directory(
    '${(await getTemporaryDirectory()).path}'
    '${Platform.pathSeparator}documents_provider',
  );

  /// Deletes files handed over to an earlier engine that nobody opened,
  /// such as when the other app cancelled.
  Future<void> cleanUp() async {
    try {
      final directory = await _directory();
      if (await directory.exists()) await directory.delete(recursive: true);
    } on Object {
      // The system clears the cache in the end.
    }
  }

  Future<Object?> handle(MethodCall call) async {
    try {
      return await _answer(call.method, call.arguments as Map);
    } on ArchiveEntryNotFound {
      throw PlatformException(code: 'not_found');
    } on NotFoundError {
      throw PlatformException(code: 'not_found');
    } on MissingPluginException {
      rethrow;
    } on Object catch (error) {
      throw PlatformException(code: 'failed', message: errorText(_l10n, error));
    }
  }

  Future<Object?> _answer(String method, Map<Object?, Object?> args) async {
    final account = args['account']! as String;
    final cursor = args['cursor'] as String?;
    int document() {
      final id = _entryId(args);
      if (id.kind != ArchiveEntryKind.document) {
        throw const ArchiveEntryNotFound();
      }
      return id.id!;
    }

    switch (method) {
      case 'list':
        return _page(
          await _browser.list(account, _entryId(args), cursor: cursor),
        );
      case 'recent':
        return _page(await _browser.recent(account));
      case 'search':
        return _page(
          await _browser.search(
            account,
            args['text']! as String,
            cursor: cursor,
          ),
        );
      case 'entry':
        return _entry(await _browser.entry(account, _entryId(args)));
      case 'open':
        final opened = await _browser.open(
          account,
          document(),
          mimeType: args['mimeType'] as String?,
          forWriting: args['forWriting'] == true,
        );
        return {
          'path': await _write(opened.file.bytes),
          'mimeType': opened.file.mimeType,
          'revision': opened.revision,
        };
      case 'revision':
        return _browser.revision(account, document());
      case 'thumbnail':
        return _write(await _browser.thumbnail(account, document()));
      case 'rename':
        await _browser.rename(account, document(), args['name']! as String);
        return null;
      case 'delete':
        await _browser.delete(account, document());
        return null;
      case 'saveVersion':
        final saved = await _browser.saveVersion(
          account,
          document(),
          path: args['path']! as String,
          name: args['name']! as String,
          mimeType: args['mimeType']! as String,
          revision: args['revision'] as String?,
          libraryId: args['libraryId'] as int?,
        );
        return saved.name;
      case 'queueUpload':
        final folder = _entryId(args);
        await _browser.queueUpload(
          account,
          args['item']! as String,
          path: args['path']! as String,
          name: args['name']! as String,
          mimeType: args['mimeType']! as String,
          libraryId: folder.kind == ArchiveEntryKind.library ? folder.id : null,
        );
        return null;
      case 'sendUploads':
        await _browser.sendUploads(account);
        return null;
      case 'savedFile':
        final saved = await _browser.savedFile(
          account,
          args['item']! as String,
        );
        return {
          'id': switch (saved.documentId) {
            final id? => '${ArchiveEntryId.document(id)}',
            null => null,
          },
          'path': saved.staged?.path,
          'name': saved.staged?.name,
          'mimeType': saved.staged?.mimeType,
        };
      default:
        throw MissingPluginException('No answer to $method');
    }
  }

  static ArchiveEntryId _entryId(Map<Object?, Object?> args) =>
      ArchiveEntryId.tryParse(args['id']! as String) ??
      (throw const ArchiveEntryNotFound());

  Future<String> _write(Uint8List bytes) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final file = File(
      '${directory.path}${Platform.pathSeparator}${randomName()}',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Map<String, Object?> _page(ArchivePage page) => {
    'entries': [for (final entry in page.entries) _entry(entry)],
    'cursor': page.nextCursor,
    'notice': switch (page.notice) {
      ArchiveNotice.offline => _l10n.providerOffline,
      null => null,
    },
  };

  static Map<String, Object?> _entry(ArchiveEntry entry) => {
    'id': '${entry.id}',
    'name': entry.name,
    'mimeType': entry.mimeType,
    'modified': entry.modified?.millisecondsSinceEpoch,
    'libraryId': entry.libraryId,
    'canCreate': entry.canCreate,
    'canWrite': entry.canWrite,
    'canRename': entry.canRename,
    'canDelete': entry.canDelete,
  };
}
