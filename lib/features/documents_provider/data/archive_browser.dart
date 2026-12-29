import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../../../core/background/app_locks.dart';
import '../../../core/background/device_state.dart';
import '../../../core/background/queue_change_signal.dart';
import '../../../core/cache/app_cache.dart';
import '../../../core/capabilities/capabilities.dart';
import '../../../core/chat_history/chat_history_store.dart';
import '../../../core/clock/now.dart';
import '../../../core/connection/connection_controller.dart';
import '../../../core/credentials/credential_store.dart';
import '../../../core/instance/cursor_page.dart';
import '../../../core/instance/instance_connection.dart';
import '../../../core/instance/instance_error.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/logging/log_redaction.dart';
import '../../../core/notifications/local_notifications.dart';
import '../../../core/pinned_documents/pinned_documents_store.dart';
import '../../../core/preferences/preference_store.dart';
import '../../../core/upload/account_data_guard.dart';
import '../../../core/upload/upload_library_store.dart';
import '../../../core/upload/upload_queue_store.dart';
import '../../../core/upload/upload_staging_store.dart';
import '../../../core/upload/watched_folder_store.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../chat/data/saved_chat.dart';
import '../../documents/data/document.dart';
import '../../documents/data/document_binary_cache.dart';
import '../../documents/data/document_file.dart';
import '../../documents/data/document_metadata.dart';
import '../../documents/data/document_pages_repository.dart';
import '../../documents/data/document_query.dart';
import '../../documents/data/document_update.dart';
import '../../documents/data/documents_repository.dart';
import '../../upload/data/upload_ids.dart';
import '../../upload/data/upload_queue_sender.dart';
import '../../upload/data/upload_repository.dart';
import '../../watched_folders/data/watched_folder_alerts.dart';
import 'archive_change_signal.dart';
import 'archive_entry_id.dart';
import 'change_kept_notice.dart';
import 'document_versions.dart';

/// The Account, or the entry in it, does not exist (any longer).
class ArchiveEntryNotFound implements Exception {
  const ArchiveEntryNotFound();

  @override
  String toString() => 'ArchiveEntryNotFound';
}

/// One line of a folder in Android's file picker.
class ArchiveEntry {
  const ArchiveEntry.folder(this.id, this.name, {this.canCreate = false})
    : mimeType = null,
      modified = null,
      libraryId = null,
      canWrite = false,
      canRename = false,
      canDelete = false;

  const ArchiveEntry.document(
    this.id,
    this.name, {
    required String this.mimeType,
    this.modified,
    this.libraryId,
    this.canWrite = false,
    this.canRename = false,
    this.canDelete = false,
  }) : canCreate = false;

  final ArchiveEntryId id;

  /// The folder's name, or the Document's title with its file extension.
  final String name;

  /// The type of the file [ArchiveBrowser.open] gives; null for a folder.
  final String? mimeType;
  final DateTime? modified;

  /// The Library of a Document; null when it is in none.
  final int? libraryId;

  /// Whether files may be saved into the folder.
  final bool canCreate;

  final bool canWrite;
  final bool canRename;
  final bool canDelete;
}

/// Something to tell the user above a folder's entries.
enum ArchiveNotice {
  /// The Instance is out of reach: only pinned Documents are shown.
  offline,
}

/// One page of a folder or a search.
class ArchivePage {
  const ArchivePage(this.entries, {this.nextCursor, this.notice});

  final List<ArchiveEntry> entries;
  final String? nextCursor;
  final ArchiveNotice? notice;
}

/// The file of a Document handed to another app. [revision] names the
/// version it is of, when it was opened to be changed.
typedef OpenedFile = ({DocumentFile file, String? revision});

/// Where a file saved by another app is now: still on the device
/// ([staged]), or stored as a Document ([documentId]).
typedef SavedFile = ({int? documentId, StagedUploadFile? staged});

/// What became of a changed file: a new [stored] version of its Document,
/// or [queued] as a new Document, as the Instance could not take it.
enum SavedVersion { stored, queued }

/// The archive of every Account as Android's file picker shows it: folders,
/// search and files, and what other apps change there. The headless engine
/// behind the `DocumentsProvider` runs it (ADR 0010).
///
/// Each call names its Account and works with that Account's credentials
/// and local data, whichever Account is active in the app. An Account the
/// user signed out of is [ArchiveEntryNotFound]. Reads every device seam
/// from [container], so tests run it with fakes.
class ArchiveBrowser {
  ArchiveBrowser(this._container, {required this._l10n});

  final ProviderContainer _container;
  final AppLocalizations _l10n;
  final _sessions = <String, _Session>{};

  /// How many Documents one page of a folder holds.
  static const pageSize = 100;

  /// How many Documents the picker's "Recent" gets.
  static const recentCount = 30;

  T _read<T>(ProviderListenable<T> provider) => _container.read(provider);

  /// The work of the Account [accountId], as it is signed in now.
  Future<_Session> _session(String accountId) async {
    final accounts = (await _read(credentialStoreProvider).read()).accounts;
    final account = accounts.where((a) => a.id == accountId).firstOrNull;
    final open = _sessions[accountId];
    if (account == null) {
      _sessions.remove(accountId)?.close();
      throw const ArchiveEntryNotFound();
    }
    if (open != null && open.isOf(account)) return open;
    open?.close();
    return _sessions[accountId] = _Session(_container, account);
  }

  /// Runs [work], which keeps files of the Account [accountId] on the
  /// device. When the user signed out meanwhile, those are deleted again.
  Future<T> _keeping<T>(
    String accountId,
    Future<T> Function(_Session session) work,
  ) async {
    final session = await _session(accountId);
    final result = await work(session);
    try {
      await _session(accountId);
    } on ArchiveEntryNotFound {
      await session.cache.clear();
      await session.pinned.clear();
      rethrow;
    }
    return result;
  }

  /// Closes every connection.
  void close() {
    for (final session in _sessions.values) {
      session.close();
    }
    _sessions.clear();
  }

  /// One page of the folder [folder].
  Future<ArchivePage> list(
    String accountId,
    ArchiveEntryId folder, {
    String? cursor,
  }) async {
    final session = await _session(accountId);
    return switch (folder.kind) {
      ArchiveEntryKind.root => await _top(session),
      ArchiveEntryKind.allDocuments => await _documents(
        session,
        const DocumentQuery(sort: _newestFirst),
        cursor,
      ),
      ArchiveEntryKind.library => await _documents(
        session,
        DocumentQuery(sort: _newestFirst, libraryId: folder.id),
        cursor,
      ),
      ArchiveEntryKind.correspondent => await _documents(
        session,
        DocumentQuery(
          sort: _newestFirst,
          libraryId: folder.libraryId,
          correspondentIds: [folder.id!],
        ),
        cursor,
      ),
      ArchiveEntryKind.documentType => await _documents(
        session,
        DocumentQuery(
          sort: _newestFirst,
          libraryId: folder.libraryId,
          documentTypeIds: [folder.id!],
        ),
        cursor,
      ),
      ArchiveEntryKind.tag => await _documents(
        session,
        DocumentQuery(
          sort: _newestFirst,
          libraryId: folder.libraryId,
          tags: TagFilter([folder.id!]),
        ),
        cursor,
      ),
      ArchiveEntryKind.savedView => await _savedView(
        session,
        folder.id!,
        cursor,
      ),
      ArchiveEntryKind.libraries => ArchivePage(
        _libraryFolders(await session.capabilities()),
      ),
      ArchiveEntryKind.savedViews => ArchivePage([
        for (final view in await session.documents.fetchSavedViews())
          if (view.query != null)
            ArchiveEntry.folder(
              ArchiveEntryId(ArchiveEntryKind.savedView, id: view.id),
              _fileName(view.name),
            ),
      ]),
      ArchiveEntryKind.correspondents => await _metadata(
        session,
        ArchiveEntryKind.correspondent,
        (m) => m.correspondents,
      ),
      ArchiveEntryKind.documentTypes => await _metadata(
        session,
        ArchiveEntryKind.documentType,
        (m) => m.documentTypes,
      ),
      ArchiveEntryKind.tags => await _metadata(
        session,
        ArchiveEntryKind.tag,
        (m) => m.tags,
      ),
      ArchiveEntryKind.document => throw const ArchiveEntryNotFound(),
    };
  }

  /// As the app lists Documents by default.
  static const _newestFirst = DocumentSort.newestCreated;

  /// The top of an Account. What the Capabilities do not cover is left out;
  /// while they are not known (out of reach), so are Libraries and Saved
  /// Views.
  Future<ArchivePage> _top(_Session session) async {
    final capabilities = await session.capabilitiesOrNull();
    return ArchivePage([
      _fixedFolder(ArchiveEntryKind.allDocuments, capabilities),
      if (capabilities?.hasLibraries ?? false)
        _fixedFolder(ArchiveEntryKind.libraries, capabilities),
      if (capabilities?.canReadSavedViews ?? false)
        _fixedFolder(ArchiveEntryKind.savedViews, capabilities),
      _fixedFolder(ArchiveEntryKind.correspondents, capabilities),
      _fixedFolder(ArchiveEntryKind.documentTypes, capabilities),
      _fixedFolder(ArchiveEntryKind.tags, capabilities),
    ]);
  }

  /// A folder every Account has under the same name. Files can be saved to
  /// the top and to "All documents", unless uploads are known not to be
  /// allowed.
  ArchiveEntry _fixedFolder(
    ArchiveEntryKind kind,
    Capabilities? capabilities,
  ) => ArchiveEntry.folder(
    ArchiveEntryId(kind),
    switch (kind) {
      ArchiveEntryKind.allDocuments => _l10n.providerAllDocuments,
      ArchiveEntryKind.libraries => _l10n.connectionLibraries,
      ArchiveEntryKind.savedViews => _l10n.savedViews,
      ArchiveEntryKind.correspondents => _l10n.metadataTabCorrespondents,
      ArchiveEntryKind.documentTypes => _l10n.metadataTabDocumentTypes,
      ArchiveEntryKind.tags => _l10n.metadataTabTags,
      _ => _l10n.appTitle,
    },
    canCreate:
        (kind == ArchiveEntryKind.root ||
            kind == ArchiveEntryKind.allDocuments) &&
        (capabilities?.upload.isAvailable ?? true),
  );

  List<ArchiveEntry> _libraryFolders(Capabilities capabilities) => [
    for (final library in capabilities.libraries)
      _libraryFolder(library, capabilities),
  ];

  ArchiveEntry _libraryFolder(Library library, Capabilities capabilities) =>
      ArchiveEntry.folder(
        ArchiveEntryId(ArchiveEntryKind.library, id: library.id),
        _fileName(library.name),
        canCreate:
            capabilities.upload.isAvailable &&
            capabilities.uploadLibraries.any((l) => l.id == library.id),
      );

  Future<ArchivePage> _metadata(
    _Session session,
    ArchiveEntryKind kind,
    List<MetadataItem> Function(DocumentMetadata metadata) pick,
  ) async {
    final items = pick(await session.documents.fetchMetadata());
    final capabilities = await session.capabilitiesOrNull();
    final names = <String, int>{};
    for (final item in items) {
      names.update(item.name, (n) => n + 1, ifAbsent: () => 1);
    }
    return ArchivePage([
      for (final item in items)
        ArchiveEntry.folder(
          ArchiveEntryId(kind, id: item.id, libraryId: item.libraryId),
          // The same name may be in several Libraries.
          _fileName(switch (_libraryName(capabilities, item.libraryId)) {
            final library? when names[item.name]! > 1 =>
              '${item.name} ($library)',
            _ => item.name,
          }),
        ),
    ]);
  }

  static String? _libraryName(Capabilities? capabilities, int? id) =>
      capabilities?.libraries.where((l) => l.id == id).firstOrNull?.name;

  Future<ArchivePage> _savedView(
    _Session session,
    int id,
    String? cursor,
  ) async {
    final view = (await session.documents.fetchSavedViews())
        .where((v) => v.id == id)
        .firstOrNull;
    final query = view?.query;
    if (query == null) throw const ArchiveEntryNotFound();
    return _page(
      session,
      await session.documents.fetchSavedViewPage(
        query,
        cursor: cursor,
        limit: pageSize,
      ),
    );
  }

  /// One page of the Documents [query] matches. Out of reach, the pinned
  /// Documents instead where [query] names no filter they cannot be checked
  /// against.
  Future<ArchivePage> _documents(
    _Session session,
    DocumentQuery query,
    String? cursor, {
    int limit = pageSize,
    bool byAdded = false,
  }) async {
    try {
      return await _page(
        session,
        await session.documents.fetchPage(query, cursor: cursor, limit: limit),
        byAdded: byAdded,
      );
    } on InstanceError catch (error) {
      final filtered = query.copyWith(text: '', sort: _newestFirst);
      if (!_outOfReach(error) ||
          cursor != null ||
          filtered != const DocumentQuery(sort: _newestFirst)) {
        rethrow;
      }
      return ArchivePage(
        await _pinned(session, query.text),
        notice: ArchiveNotice.offline,
      );
    }
  }

  static bool _outOfReach(Object error) =>
      error is UnreachableError || error is TimeoutError;

  /// The pinned Documents whose title contains [text], with the type of
  /// their offline file.
  Future<List<ArchiveEntry>> _pinned(_Session session, String text) async {
    final wanted = text.trim().toLowerCase();
    final entries = <ArchiveEntry>[];
    for (final pin in await session.pinned.readAll()) {
      if (!pin.title.toLowerCase().contains(wanted)) continue;
      final bytes = await session.pinned.readFile(pin.documentId);
      if (bytes == null) continue;
      final mimeType = DocumentFile.fromBytes(bytes).mimeType;
      entries.add(
        ArchiveEntry.document(
          ArchiveEntryId.document(pin.documentId),
          _documentName(pin.title, mimeType),
          mimeType: mimeType,
          modified: pin.pinnedAt,
        ),
      );
    }
    return entries;
  }

  Future<ArchivePage> _page(
    _Session session,
    CursorPage<DocumentRow> page, {
    bool byAdded = false,
  }) async {
    final capabilities = await session.capabilitiesOrNull();
    return ArchivePage([
      for (final row in page.items)
        _document(row, capabilities, byAdded: byAdded),
    ], nextCursor: page.nextCursor);
  }

  /// Without [capabilities] (not known), the Document can only be read.
  /// Its date is the document's own, as in the app, or with [byAdded] when
  /// it was added.
  ArchiveEntry _document(
    DocumentRow row,
    Capabilities? capabilities, {
    bool byAdded = false,
  }) {
    final mimeType = row.mimeType ?? DocumentsProviderTypes.pdf;
    final canEdit =
        capabilities?.canEditDocument(
          libraryId: row.libraryId,
          userCanChange: row.userCanChange,
        ) ??
        false;
    return ArchiveEntry.document(
      ArchiveEntryId.document(row.id),
      _documentName(row.title, mimeType),
      mimeType: mimeType,
      modified: byAdded ? row.added ?? row.created : row.created ?? row.added,
      libraryId: row.libraryId,
      canWrite:
          capabilities?.canStoreVersion(
            libraryId: row.libraryId,
            userCanChange: row.userCanChange,
          ) ??
          false,
      canRename: canEdit,
      canDelete:
          capabilities?.canDeleteDocument(
            libraryId: row.libraryId,
            userCanChange: row.userCanChange,
          ) ??
          false,
    );
  }

  /// [title] as a file name with the extension of [mimeType].
  String _documentName(String title, String mimeType) {
    final name = _fileName(title);
    final extension = UploadFile.extensionFor(mimeType);
    if (extension == null || UploadFile.mimeTypeFor(name) == mimeType) {
      return name;
    }
    return '$name.$extension';
  }

  /// A name other apps can use for a file.
  String _fileName(String name) {
    final clean = name
        .replaceAll(RegExp(r'[/\\\x00-\x1f\x7f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return clean.isEmpty ? _l10n.calendarUntitledDocument : clean;
  }

  /// The Documents added last, dated by when they were added: the picker
  /// sorts its "Recent" by date and leaves out what is older than weeks.
  Future<ArchivePage> recent(String accountId) async => _documents(
    await _session(accountId),
    const DocumentQuery(
      sort: DocumentSort(DocumentSortField.added, descending: true),
    ),
    null,
    limit: recentCount,
    byAdded: true,
  );

  /// One page of the Documents the keyword search [text] finds.
  Future<ArchivePage> search(
    String accountId,
    String text, {
    String? cursor,
  }) async =>
      _documents(await _session(accountId), DocumentQuery(text: text), cursor);

  /// The entry [id] by itself.
  Future<ArchiveEntry> entry(String accountId, ArchiveEntryId id) async {
    final session = await _session(accountId);
    Future<ArchiveEntry> among(ArchiveEntryKind list) async =>
        (await this.list(accountId, ArchiveEntryId(list))).entries.firstWhere(
          (e) => e.id == id,
          orElse: () => throw const ArchiveEntryNotFound(),
        );
    switch (id.kind) {
      case ArchiveEntryKind.document:
        try {
          return _document(
            await session.documents.fetchDocument(id.id!),
            await session.capabilitiesOrNull(),
          );
        } on NotFoundError {
          throw const ArchiveEntryNotFound();
        } on InstanceError catch (error) {
          if (!_outOfReach(error)) rethrow;
          return (await _pinned(
            session,
            '',
          )).firstWhere((e) => e.id == id, orElse: () => throw error);
        }
      case ArchiveEntryKind.library:
        return among(ArchiveEntryKind.libraries);
      case ArchiveEntryKind.savedView:
        return among(ArchiveEntryKind.savedViews);
      case ArchiveEntryKind.correspondent:
        return among(ArchiveEntryKind.correspondents);
      case ArchiveEntryKind.documentType:
        return among(ArchiveEntryKind.documentTypes);
      case ArchiveEntryKind.tag:
        return among(ArchiveEntryKind.tags);
      default:
        return _fixedFolder(id.kind, null);
    }
  }

  /// The file of Document [id], of the type [mimeType] its entry names:
  /// for a PDF the archived one when there is one, as in the app; for any
  /// other type the original, as an archived PDF would not be what the
  /// other app asked for.
  ///
  /// The cached or offline file is used when it is of that type, except
  /// when the file is opened to be changed ([forWriting]): that needs the
  /// current one and its revision.
  Future<OpenedFile> open(
    String accountId,
    int id, {
    required String? mimeType,
    bool forWriting = false,
  }) => _keeping(accountId, (session) async {
    final isPdf = mimeType == null || mimeType == DocumentsProviderTypes.pdf;
    if (forWriting) {
      if (isPdf) return await session.pages.loadFile(id);
      final revision = await session.pages.readRevision(id);
      return (file: await session.versions.original(id), revision: revision);
    }
    if (isPdf) return (file: await session.documents.file(id), revision: null);
    final kept =
        await session.cache.readDocumentFile(id) ??
        await session.pinned.readFile(id);
    if (kept != null) {
      final file = DocumentFile.fromBytes(kept);
      if (file.mimeType == mimeType) return (file: file, revision: null);
    }
    return (file: await session.versions.original(id), revision: null);
  });

  /// The current version of Document [id], for a file that is replaced as
  /// a whole and therefore not read first.
  Future<String?> revision(String accountId, int id) async =>
      (await _session(accountId)).pages.readRevision(id);

  Future<Uint8List> thumbnail(String accountId, int id) =>
      _keeping(accountId, (session) => session.documents.thumbnail(id));

  /// Renames Document [id] to the file name [name]: its title, without the
  /// extension of its type.
  Future<void> rename(String accountId, int id, String name) async {
    final session = await _session(accountId);
    final row = await session.documents.fetchDocument(id);
    final extension = UploadFile.extensionFor(
      row.mimeType ?? DocumentsProviderTypes.pdf,
    );
    var title = name.trim();
    if (extension != null &&
        title.toLowerCase().endsWith('.$extension') &&
        title.length > extension.length + 1) {
      title = title.substring(0, title.length - extension.length - 1).trim();
    }
    if (title.isEmpty || title == row.title) return;
    await session.documents.updateDocument(id, DocumentUpdate(title: title));
    // A pin names the title it had, as after a rename in the app.
    _changed(accountId, id, ArchiveChangeKind.details);
  }

  /// Deletes Document [id] as the app does: on the Instance, then its pin
  /// and Document Chat on the device.
  Future<void> delete(String accountId, int id) async {
    final session = await _session(accountId);
    await session.documents.deleteDocument(id);
    for (final forget in [
      () => session.pinned.remove(id),
      () =>
          _read(chatHistoryStoreForAccountProvider(accountId))
              .delete(DocumentChatKey(id).id),
    ]) {
      try {
        await forget();
      } on Object {
        // The Document is gone either way.
      }
    }
    _changed(accountId, id, ArchiveChangeKind.deleted);
  }

  void _changed(String accountId, int id, ArchiveChangeKind kind) => _read(
    archiveChangeSignalProvider,
  ).notify(ArchiveChange(accountId: accountId, documentId: id, kind: kind));

  /// Stores the changed file at [path] as a new version of Document [id],
  /// unless the Document has changed on the Instance since [revision] was
  /// read.
  ///
  /// The other app has already closed the file, so it cannot be told of a
  /// failure. The file is then not lost: it goes into the upload queue as
  /// a new Document named [name] in the Document's Library [libraryId], and
  /// a notification says so.
  Future<SavedVersion> saveVersion(
    String accountId,
    int id, {
    required String path,
    required String name,
    required String mimeType,
    required String? revision,
    int? libraryId,
  }) async {
    final session = await _session(accountId);
    final file = await UploadFile.fromPath(
      path,
      name: name,
      mimeType: mimeType,
    );
    try {
      final now = await session.pages.readRevision(id);
      if (revision != null && now != null && revision != now) {
        throw const DocumentFileChangedError();
      }
      try {
        await session.versions.store(id, file);
      } on Object catch (error) {
        final unknown =
            error is DocumentVersionUnknown ||
            error is InstanceError && error.answerLost;
        if (!unknown || !await _hasNewFile(session, id, before: now)) rethrow;
      }
    } on Object catch (error) {
      _log('A changed file was not stored as a new version', error);
      await queueUpload(
        accountId,
        _read(uploadIdsProvider).newItemId(),
        path: path,
        name: name,
        mimeType: mimeType,
        libraryId: libraryId,
      );
      await _tellChangeKept();
      return SavedVersion.queued;
    }
    await _keeping(accountId, (session) => _refreshFile(session, id));
    _changed(accountId, id, ArchiveChangeKind.file);
    return SavedVersion.stored;
  }

  static const _checkFileEvery = Duration(seconds: 2);
  static const _fileChecks = 30;

  /// Whether Document [id] gets another file than the one of the revision
  /// [before] within about a minute: a store whose answer was lost worked,
  /// or was still being processed.
  Future<bool> _hasNewFile(
    _Session session,
    int id, {
    required String? before,
  }) async {
    if (before == null) return false;
    for (var check = 0; check < _fileChecks; check++) {
      if (check > 0) await _read(waitProvider)(_checkFileEvery);
      try {
        final now = await session.pages.readRevision(id);
        if (now != null && now != before) return true;
      } on InstanceError {
        // Asked again.
      }
    }
    return false;
  }

  /// Replaces the cached file and the offline copy of Document [id] with
  /// the one the Instance has now. When it cannot be read, both are
  /// dropped, so the old file is not shown again; the pin stays.
  Future<void> _refreshFile(_Session session, int id) async {
    // Each write reads the pin again: the user may have unpinned meanwhile.
    Future<bool> save({
      Uint8List? file,
      Uint8List? thumbnail,
      bool dropOld = false,
    }) => session.guard.write(() async {
      final pin = (await session.pinned.readAll())
          .where((p) => p.documentId == id)
          .firstOrNull;
      if (pin == null) return false;
      if (dropOld) await session.pinned.remove(id);
      await session.pinned.save(
        pin,
        fileBytes: file,
        thumbnailBytes: thumbnail,
      );
      return true;
    });

    try {
      await session.cache.removeDocumentBinaries(id);
      // Dropped first: a file that cannot be read again must not stay.
      if (!await save(dropOld: true)) return;
      if (!await save(file: (await session.pages.loadFile(id)).file.bytes)) {
        return;
      }
      await save(thumbnail: await session.documents.thumbnail(id));
    } on Object catch (error) {
      _log('Could not refresh the offline copy of a Document', error);
    }
  }

  /// Tells the user of a change kept as a new Document: by notification,
  /// or, where those are not allowed, in the app when it is next opened.
  Future<void> _tellChangeKept() async {
    var shown = false;
    try {
      shown = await _read(localNotificationsProvider).showProviderAlert(
        channelName: _l10n.providerAlertChannel,
        title: _l10n.providerChangeKeptTitle,
        body: _l10n.providerChangeKeptBody,
      );
    } on Object catch (error) {
      _log('Could not show a notification', error);
    }
    if (shown) return;
    try {
      await ChangeKeptNotice(_read(preferenceStoreProvider)).leave();
    } on Object catch (error) {
      _log('Could not keep a notice for the app', error);
    }
  }

  /// Adds the file at [path], which another app saved into the archive, to
  /// the Account's upload queue under [itemId]. It goes to the Library
  /// [libraryId], or else to the Account's upload Library. Send it with
  /// [sendUploads].
  Future<void> queueUpload(
    String accountId,
    String itemId, {
    required String path,
    required String name,
    required String mimeType,
    int? libraryId,
  }) async {
    final session = await _session(accountId);
    final queue = _read(uploadQueueStoreForAccountProvider(accountId));
    final staging = _read(uploadStagingStoreForAccountProvider(accountId));
    final library = await _uploadLibrary(session, libraryId);
    await session.guard.write(() async {
      final staged = await staging.stage(
        itemId,
        await UploadFile.fromPath(path, name: name, mimeType: mimeType),
      );
      try {
        await queue.merge(
          changed: [
            PersistedUploadItem(
              id: itemId,
              fileName: name,
              kind: PersistedUploadKind.waiting,
              createdAtMs: _read(nowProvider)().millisecondsSinceEpoch,
              stagedPath: staged.path,
              mimeType: staged.mimeType,
              fileLength: staged.length,
              idempotencyKey: _read(uploadIdsProvider).newIdempotencyKey(),
              library: library,
            ),
          ],
        );
      } on Object {
        // No item names the copy: nothing else would delete it.
        await staging.delete(staged.path);
        rethrow;
      }
    });
    _read(queueChangeSignalProvider).notify(accountId);
  }

  Future<UploadLibrary?> _uploadLibrary(_Session session, int? id) async {
    if (id != null) {
      final name = _libraryName(await session.capabilitiesOrNull(), id);
      return UploadLibrary(id: id, name: name ?? '$id');
    }
    try {
      return await _read(
        uploadLibraryStoreForAccountProvider(session.account.id),
      ).read();
    } on Object {
      return null;
    }
  }

  /// Sends the Account's upload queue, unless the app is sending it
  /// itself. What fails stays there for the app, which offers to try again.
  Future<void> sendUploads(String accountId) async {
    final session = await _session(accountId);
    final Capabilities capabilities;
    try {
      capabilities = await session.capabilities();
    } on InstanceError catch (error) {
      _log('Uploads from other apps wait for the Instance', error);
      return;
    }
    if (!capabilities.upload.isAvailable) return;
    final sender = UploadQueueSender(
      accountId: accountId,
      queue: _read(uploadQueueStoreForAccountProvider(accountId)),
      staging: _read(uploadStagingStoreForAccountProvider(accountId)),
      watchedFolders: GuardedWatchedFolderStore(
        _read(watchedFolderStoreForAccountProvider(accountId)),
        session.guard,
      ),
      repository: session.uploads,
      locks: _read(appLocksProvider),
      signal: _read(queueChangeSignalProvider),
      now: _read(nowProvider),
      isMetered: _read(deviceStateProvider).isMeteredNetwork,
      wait: _read(waitProvider),
      guard: session.guard,
    );
    for (var attempt = 0; attempt < _sendAttempts; attempt++) {
      if (attempt > 0) {
        await _read(waitProvider)(_sendAgainAfter);
        if ((await sender.waiting()).isEmpty) return;
      }
      final result = await sender.send(
        canTrack: capabilities.canTrackProcessing,
        capabilities: capabilities,
      );
      // In the background the app holds the lock for a moment only, without
      // sending; in the foreground it sends what is waiting itself.
      if (result.busy) continue;
      await _tellOfWatchedFolders(result);
      return;
    }
  }

  static const _sendAttempts = 5;
  static const _sendAgainAfter = Duration(seconds: 2);

  /// The queue holds files of Watched Folders too, and what [result] says
  /// of them is told only once.
  Future<void> _tellOfWatchedFolders(UploadSendResult result) async {
    final alerts = _read(watchedFolderAlertsProvider);
    try {
      if (result.failing.isNotEmpty) await alerts.failing(result.failing);
      for (final folder in result.unavailableLibraries) {
        await alerts.libraryUnavailable(folder);
      }
    } on Object catch (error) {
      _log('Could not show a notification', error);
    }
  }

  /// Where the file another app saved as [itemId] is now.
  Future<SavedFile> savedFile(String accountId, String itemId) async {
    final session = await _session(accountId);
    final item = (await _read(
      uploadQueueStoreForAccountProvider(accountId),
    ).read()).where((i) => i.id == itemId).firstOrNull;
    if (item == null) throw const ArchiveEntryNotFound();
    if (item.documentId case final id?) return (documentId: id, staged: null);
    if (item.stagedPath case final path?
        when await _read(uploadStagingStoreForAccountProvider(accountId))
            .exists(path)) {
      return (
        documentId: null,
        staged: StagedUploadFile(
          path: path,
          name: item.fileName,
          mimeType: item.mimeType ?? UploadFile.typeOf(item.fileName),
          length: item.fileLength ?? 0,
        ),
      );
    }
    if (item.taskId case final task?) {
      final update = await session.uploads.fetchProcessingUpdate(
        TaskTarget(task),
      );
      if (update?.documentId case final id?) {
        return (documentId: id, staged: null);
      }
    }
    throw const ArchiveEntryNotFound();
  }

  void _log(String message, Object error) => unawaited(
    _read(appLoggerProvider).warning(
      'documents-provider',
      message,
      detail: describeErrorForLog(error),
    ),
  );
}

/// The types the picker's entries name.
abstract final class DocumentsProviderTypes {
  static const pdf = 'application/pdf';

  /// Every type a Document's file may have, for the picker to leave the
  /// archive out when another app asks for something else, such as music.
  static List<String> get accepted => ['image/*', ...UploadFile.mimeTypes];
}

/// The connection, repositories and local data of one Account.
class _Session {
  _Session(this._container, this.account)
    : _connection = _container
          .read(instanceClientFactoryProvider)
          .connect(account.credentials);

  final ProviderContainer _container;
  final Account account;
  final InstanceConnection _connection;

  /// How long the Capabilities are used before they are detected again.
  static const _capabilitiesFor = Duration(minutes: 5);

  Future<Capabilities>? _capabilities;
  DateTime? _detectedAt;

  T _read<T>(ProviderListenable<T> provider) => _container.read(provider);

  /// Whether [other] is this Account with the same credentials, Proxy
  /// Headers and Client Certificate included.
  bool isOf(Account other) =>
      jsonEncode(account.toJson()) == jsonEncode(other.toJson());

  late final AppCache cache = _read(appCacheForAccountProvider(account.id));
  late final PinnedDocumentsStore pinned = _read(
    pinnedDocumentsStoreForAccountProvider(account.id),
  );
  late final DocumentsRepository documents = documentsRepositoryFor(
    _connection,
    cache: cache,
    pinned: pinned,
  );
  late final DocumentPagesRepository pages = documentPagesRepositoryFor(
    _connection,
    cache: cache,
  );
  late final UploadRepository uploads = uploadRepositoryFor(_connection);
  late final DocumentVersions versions = DocumentVersions.of(
    _connection,
    uploads: uploads,
    wait: _read(waitProvider),
  );

  /// Keeps this work from writing data back once the user signed out.
  late final AccountDataGuard guard = AccountDataGuard(
    accountId: account.id,
    locks: _read(appLocksProvider),
    signedIn: () async => (await _read(
      credentialStoreProvider,
    ).read()).accounts.any((a) => a.id == account.id),
  );

  Future<Capabilities> capabilities() async {
    final now = _read(nowProvider)();
    final at = _detectedAt;
    if (_capabilities == null ||
        at == null ||
        now.difference(at) > _capabilitiesFor) {
      _detectedAt = now;
      _capabilities = _connection.detectCapabilities();
    }
    final detecting = _capabilities!;
    try {
      return await detecting;
    } on Object {
      // Detected again by the next call.
      if (identical(_capabilities, detecting)) _capabilities = null;
      rethrow;
    }
  }

  Future<Capabilities?> capabilitiesOrNull() async {
    try {
      return await capabilities();
    } on InstanceError {
      return null;
    }
  }

  void close() => _connection.close();
}
