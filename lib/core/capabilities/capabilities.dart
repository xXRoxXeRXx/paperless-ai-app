import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../connection/connection_controller.dart';
import '../instance/instance_auth.dart';
import '../instance/instance_client.dart';
import '../instance/instance_connection.dart';
import '../instance/instance_type.dart';
import '../instance/instance_version.dart';
import '../instance/library.dart';
import '../instance/paperless_ngx_auth.dart';
import '../instance/paperless_ngx_client.dart';
import '../instance/scope_probe.dart';
import '../instance/session_info.dart';

export '../instance/instance_type.dart' show InstanceType;
export '../instance/library.dart' show Library, LibraryRole;

/// Whether a function of the app can be used, and if not, why.
enum Access {
  available,

  /// The API Key lacks the permission (scope) for it.
  missingPermission,

  /// The Instance has the function switched off (chat without RAG, no
  /// date recognition, AI off on Paperless-ngx).
  disabledOnInstance,

  /// Built-in Archive only: the key may upload, but there is no Library the
  /// user may add Documents to.
  noWritableLibrary,

  /// The Instance Type has no such function, such as the Calendar on
  /// Paperless-ngx.
  /// Its entry points are left out rather than explained.
  unsupportedByInstanceType;

  bool get isAvailable => this == Access.available;
}

/// What the user may do with one kind of metadata (tags, correspondents or
/// document types): add, change (rename, recolour) and delete items.
class MetadataRights {
  const MetadataRights({
    this.add = false,
    this.change = false,
    this.delete = false,
  });

  static const all = MetadataRights(add: true, change: true, delete: true);
  static const none = MetadataRights();

  final bool add;
  final bool change;
  final bool delete;

  bool get any => add || change || delete;
}

/// What the user may do with Saved Views: save the Document list as one
/// (in the navigation, too), and rename and delete those they may change.
/// Each needs reading them, too: a saved view opens at once.
class SavedViewRights {
  const SavedViewRights({
    this.add = false,
    this.change = false,
    this.delete = false,
    this.pin = false,
  });

  static const all = SavedViewRights(
    add: true,
    change: true,
    delete: true,
    pin: true,
  );
  static const none = SavedViewRights();

  final bool add;
  final bool change;
  final bool delete;

  /// A new view may go in the navigation: Paperless-AI. Paperless-ngx
  /// keeps its sidebar in the user's UI settings, which the app leaves
  /// alone.
  final bool pin;
}

/// What the user may do with Document Notes on Paperless-ngx.
class NoteRights {
  const NoteRights({this.read = false, this.add = false, this.delete = false});

  static const none = NoteRights();

  final bool read;
  final bool add;
  final bool delete;
}

/// The functions an [InstanceType] has at all, whatever the permissions.
extension InstanceTypeFunctions on InstanceType {
  /// The semantic search of Paperless-AI.
  bool get hasSemanticSearch => this == InstanceType.paperlessAi;

  /// The Calendar of dates found in Documents.
  bool get hasCalendar => this == InstanceType.paperlessAi;

  /// Chat is an optional extra, mostly switched off, so the app offers it
  /// only once the Capabilities allowed it: Paperless-ngx. On Paperless-AI
  /// Chat always shows and explains why it is not available.
  bool get chatIsOptional => this == InstanceType.paperlessNgx;
}

/// Why selected Documents cannot be merged ([Capabilities.mergeBlocker]).
enum MergeBlocker {
  /// Fewer than two Documents are selected.
  tooFew,

  /// Some selected Document is not a PDF.
  notPdf,

  /// The selected Documents are in different Libraries (Paperless-AI).
  mixedLibraries,

  /// The user may not merge these Documents.
  notAllowed,
}

/// What the connected Instance allows the app to do: derived from its
/// Instance Type, archive mode and the permissions (scopes) of the API Key,
/// or on Paperless-ngx from the user's permissions.
///
/// Read it through [capabilitiesProvider]; never decide from the archive
/// mode or a scope directly.
class Capabilities {
  const Capabilities({
    this.instanceType = InstanceType.paperlessAi,
    required this.archiveMode,
    required this.instanceVersion,
    required this.canRead,
    required this.archiveChat,
    required this.documentChat,
    this.aiSuggestions = Access.unsupportedByInstanceType,
    required this.upload,
    required this.hasLibraries,
    this.canWrite = false,
    this.canDelete = false,
    this.canManageMetadata = false,
    this.shareLinksAvailable = false,
    this.shareLinkListAvailable = false,
    this.shareLinksRevocable = true,
    this.canViewTasks = false,
    this.canReadSavedViews = false,
    this.savedViewRights = SavedViewRights.none,
    this.calendar = Access.disabledOnInstance,
    this.trash = Access.disabledOnInstance,
    this.deleteMovesToTrash = false,
    this.libraries = const [],
    this.uploadLibraries = const [],
    this.ownerLibraries = const [],
    this.user,
    this.noteRights = NoteRights.none,
    MetadataRights? tagRights,
    MetadataRights? correspondentRights,
    MetadataRights? documentTypeRights,
  }) : tagRights =
           tagRights ??
           (canManageMetadata ? MetadataRights.all : MetadataRights.none),
       correspondentRights =
           correspondentRights ??
           (canManageMetadata ? MetadataRights.all : MetadataRights.none),
       documentTypeRights =
           documentTypeRights ??
           (canManageMetadata ? MetadataRights.all : MetadataRights.none);

  /// Derives the Capabilities from what the Instance reported.
  ///
  /// [scopes] come from scope probes; [libraries] from `GET /api/libraries`
  /// (empty without Libraries).
  factory Capabilities.derive({
    required SessionInfo session,
    required KeyScopes scopes,
    required List<Library> libraries,
  }) {
    final archive = session.archive!;
    final isAdmin =
        session.user == null || session.user!.role == UserRole.admin;
    bool writable(Library l) =>
        l.role == LibraryRole.editor ||
        l.role == LibraryRole.owner ||
        (l.role == null && isAdmin);
    bool owned(Library l) =>
        l.role == LibraryRole.owner || (l.role == null && isAdmin);

    final Access upload;
    if (!scopes.upload) {
      upload = Access.missingPermission;
    } else if (archive.hasLibraries && !libraries.any(writable)) {
      upload = Access.noWritableLibrary;
    } else {
      upload = Access.available;
    }

    final documentChat = scopes.chat
        ? Access.available
        : Access.missingPermission;
    final trash = !archive.hasTrash
        ? Access.disabledOnInstance
        : scopes.read
        ? Access.available
        : Access.missingPermission;
    return Capabilities(
      archiveMode: archive.mode,
      instanceVersion: session.version,
      user: session.user,
      canRead: scopes.read,
      canWrite: scopes.write,
      canDelete: scopes.delete,
      canReadSavedViews: session.user != null && scopes.read,
      // Every change of a view needs `write` and the user's own view.
      savedViewRights: session.user != null && scopes.read && scopes.write
          ? SavedViewRights.all
          : SavedViewRights.none,
      canManageMetadata: archive.canManageMetadata && scopes.metadata,
      shareLinksAvailable:
          archive.mode == ArchiveMode.builtIn &&
          archive.shareLinks &&
          scopes.read &&
          scopes.write,
      shareLinkListAvailable: archive.shareLinkList,
      archiveChat: session.ragEnabled
          ? documentChat
          : Access.disabledOnInstance,
      documentChat: documentChat,
      upload: upload,
      calendar: !scopes.read
          ? Access.missingPermission
          : session.calendarEnabled
          ? Access.available
          : Access.disabledOnInstance,
      trash: trash,
      deleteMovesToTrash: archive.deletesToTrash,
      hasLibraries: archive.hasLibraries,
      libraries: archive.hasLibraries ? libraries : const [],
      uploadLibraries: archive.hasLibraries
          ? libraries.where(writable).toList()
          : const [],
      ownerLibraries: archive.hasLibraries
          ? libraries.where(owned).toList()
          : const [],
    );
  }

  /// Derives the Capabilities of a Paperless-ngx Instance from what
  /// `GET /api/ui_settings/` reported for the user behind the API Token.
  ///
  /// Reading needs `view_document`, adding Documents
  /// `add_document`, editing `change_document` and
  /// deleting `delete_document`; a superuser has every
  /// permission. Each Document may further restrict editing (see
  /// [canEditDocument]). The trash needs `delete_document`.
  /// Chat and AI suggestions need the Instance's AI switched on, and
  /// `view_document` or `change_document`.
  /// Every function Paperless-ngx does not offer through the app yet is
  /// [Access.unsupportedByInstanceType] or false. There are no Libraries.
  factory Capabilities.deriveNgx(PaperlessNgxProfile profile) {
    bool may(String permission) =>
        profile.isSuperuser || profile.permissions.contains(permission);
    MetadataRights rights(String model) => MetadataRights(
      add: may('add_$model'),
      change: may('change_$model'),
      delete: may('delete_$model'),
    );
    final tagRights = rights('tag');
    final correspondentRights = rights('correspondent');
    final documentTypeRights = rights('documenttype');
    final notesNeedDocumentPermissions = switch (profile.version) {
      final version? => isVersionAtLeast(
        version,
        paperlessNgxNotesNeedDocumentPermissionsVersion,
      ),
      null => false,
    };
    final readNotes =
        profile.notesEnabled &&
        may(ngxViewNotePermission) &&
        (!notesNeedDocumentPermissions || may(ngxViewDocumentPermission));
    final changeForNotes =
        !notesNeedDocumentPermissions || may(ngxChangeDocumentPermission);
    const unsupported = Access.unsupportedByInstanceType;
    const type = InstanceType.paperlessNgx;
    assert(!type.hasCalendar);
    Access ai(String permission) => !profile.aiEnabled
        ? Access.disabledOnInstance
        : may(permission)
        ? Access.available
        : Access.missingPermission;
    final chat = ai(ngxViewDocumentPermission);
    return Capabilities(
      instanceType: type,
      archiveMode: null,
      instanceVersion: profile.version,
      user: profile.user,
      canRead: may(ngxViewDocumentPermission),
      canWrite: may(ngxChangeDocumentPermission),
      canDelete: may(ngxDeleteDocumentPermission),
      canManageMetadata:
          tagRights.any || correspondentRights.any || documentTypeRights.any,
      tagRights: tagRights,
      correspondentRights: correspondentRights,
      documentTypeRights: documentTypeRights,
      shareLinksAvailable:
          may(ngxViewShareLinkPermission) && may(ngxAddShareLinkPermission),
      shareLinkListAvailable: may(ngxViewShareLinkPermission),
      shareLinksRevocable: may(ngxDeleteShareLinkPermission),
      canViewTasks: may(ngxViewTaskPermission),
      canReadSavedViews: may(ngxViewSavedViewPermission),
      savedViewRights: may(ngxViewSavedViewPermission)
          ? SavedViewRights(
              add: may(ngxAddSavedViewPermission),
              change: may(ngxChangeSavedViewPermission),
              delete: may(ngxDeleteSavedViewPermission),
            )
          : SavedViewRights.none,
      noteRights: NoteRights(
        read: readNotes,
        add: readNotes && changeForNotes && may(ngxAddNotePermission),
        delete: readNotes && changeForNotes && may(ngxDeleteNotePermission),
      ),
      archiveChat: chat,
      documentChat: chat,
      aiSuggestions: ai(ngxChangeDocumentPermission),
      calendar: unsupported,
      trash: may(ngxDeleteDocumentPermission)
          ? Access.available
          : Access.missingPermission,
      deleteMovesToTrash: true,
      upload: may(ngxAddDocumentPermission)
          ? Access.available
          : Access.missingPermission,
      hasLibraries: false,
    );
  }

  /// Paperless-AI or Paperless-ngx.
  final InstanceType instanceType;

  /// Built-in Archive or Companion Mode; null on Paperless-ngx.
  final ArchiveMode? archiveMode;

  /// Release of the Instance's software, for example `4.8.0` for
  /// Paperless-AI or `2.20.0` for Paperless-ngx. Null when the Instance did
  /// not tell.
  final String? instanceVersion;

  bool get _isPaperlessAi => instanceType == InstanceType.paperlessAi;

  /// The user behind the API Key. Null when the Instance reports no user (for
  /// example with a legacy global key).
  final SessionUser? user;

  /// How to address the user: the display name, or else the username.
  String? get userName => user?.displayName ?? user?.username;

  /// The key may read Documents (`read` scope).
  final bool canRead;

  /// The key may change Documents and restore them from Trash (`write` scope).
  final bool canWrite;

  /// The key may delete Documents (`delete` scope).
  final bool canDelete;

  /// The Instance supports managing metadata and the key has the `metadata`
  /// scope. Use [canManageMetadataItem] to also check Library write access.
  final bool canManageMetadata;

  /// A tag may be saved without a colour: Paperless-AI keeps none, while
  /// Paperless-ngx gives every tag one.
  bool get tagColorOptional => _isPaperlessAi;

  /// The Instance offers Share Links (Built-in Archive, switched on) and the
  /// key has the `read` and `write` scopes. Use [canShareLinks] to also
  /// check Library write access.
  final bool shareLinksAvailable;

  /// The Instance offers `GET /api/share-links` (Paperless-AI 4.9.0+).
  /// Use [shareLinksOverview] to check all prerequisites including Library
  /// write access. On Paperless-ngx: `view_sharelink`.
  final bool shareLinkListAvailable;

  /// On Paperless-ngx: `delete_sharelink`. Paperless-AI lets
  /// whoever may share a Document revoke its links.
  final bool shareLinksRevocable;

  /// Whether the user may list, create and revoke the Share Links of a
  /// Document belonging to [libraryId]. Needs [shareLinksAvailable]; with Libraries,
  /// the user must also have write access (`editor`, `owner`, or admin) to
  /// that Library. On Paperless-ngx [shareLinksAvailable] means
  /// `view_sharelink` and `add_sharelink`, and the
  /// Document's own [userCanChange] must allow it (null counts as allowed).
  bool canShareLinks({int? libraryId, bool? userCanChange}) =>
      shareLinksAvailable &&
      (_isPaperlessAi
          ? _hasLibraryAccess(uploadLibraries, libraryId)
          : userCanChange ?? true);

  /// Whether the user may revoke Share Links: [shareLinksRevocable] and,
  /// on Paperless-AI, sharing.
  bool get canRevokeShareLinks =>
      shareLinksRevocable && (!_isPaperlessAi || shareLinksAvailable);

  /// Whether the app-wide Share links overview is available: needs
  /// [shareLinkListAvailable] and everything [canShareLinks] needs (Built-in
  /// Archive, `archive.shareLinks`, `read` + `write` scopes, and at least one
  /// writable Library when Libraries are enabled). On Paperless-ngx it
  /// needs only [shareLinkListAvailable].
  bool get shareLinksOverview =>
      shareLinkListAvailable && (!_isPaperlessAi || canShareLinks());

  /// What the user may do with tags; on Paperless-AI all or nothing, as
  /// [canManageMetadata]. On Paperless-ngx from `add_tag`,
  /// `change_tag` and `delete_tag`.
  final MetadataRights tagRights;

  /// What the user may do with correspondents; see [tagRights].
  final MetadataRights correspondentRights;

  /// What the user may do with document types; see [tagRights].
  final MetadataRights documentTypeRights;

  /// Whether the user may add an item with [rights] (one kind's) in
  /// [libraryId]; see [canManageMetadataItem].
  bool canAddMetadataItem(MetadataRights rights, {int? libraryId}) =>
      rights.add && canManageMetadataItem(libraryId: libraryId);

  /// Whether the user may rename or recolour an item with [rights] (its
  /// kind's) in [libraryId]; [userCanChange] is the item's own permission
  /// (Paperless-ngx), null counting as allowed.
  bool canChangeMetadataItem(
    MetadataRights rights, {
    int? libraryId,
    bool? userCanChange,
  }) =>
      rights.change &&
      (userCanChange ?? true) &&
      canManageMetadataItem(libraryId: libraryId);

  /// Whether the user may delete an item; as [canChangeMetadataItem].
  bool canDeleteMetadataItem(
    MetadataRights rights, {
    int? libraryId,
    bool? userCanChange,
  }) =>
      rights.delete &&
      (userCanChange ?? true) &&
      canManageMetadataItem(libraryId: libraryId);

  /// Whether the user may create, rename or delete a tag, correspondent or
  /// document type belonging to [libraryId]. Needs [canManageMetadata]; in
  /// the Built-in Archive with Libraries, the user must also have write access
  /// (`editor`, `owner`, or admin) to that Library (or at least one Library
  /// when [libraryId] is null).
  bool canManageMetadataItem({int? libraryId}) =>
      canManageMetadata && _hasLibraryAccess(uploadLibraries, libraryId);

  /// On Paperless-ngx: `view_paperlesstask`, which reading an
  /// upload's task needs.
  final bool canViewTasks;

  /// Whether the Saved Views of the Instance may be read: on Paperless-AI
  /// a user is behind the API Key (a key without one has none) and it may
  /// read Documents; on Paperless-ngx `view_savedview`.
  final bool canReadSavedViews;

  /// What the user may do with Saved Views, beyond reading them: on
  /// Paperless-AI all of it with the `write` scope and a user behind the
  /// key; on Paperless-ngx `add_savedview`, `change_savedview` and
  /// `delete_savedview`. Changing one view also needs
  /// that view's own permission (`SavedView.canChange`).
  final SavedViewRights savedViewRights;

  /// The Processing Status of an uploaded Document can be followed: the
  /// Built-in Archive returns the stored Document and the key may read it.
  /// Companion Mode returns no Document to follow. Paperless-ngx returns
  /// the upload's task, which the user may read with [canViewTasks].
  bool get canTrackProcessing => _isPaperlessAi
      ? archiveMode == ArchiveMode.builtIn && canRead
      : canRead && canViewTasks;

  /// Whether uploads may go to a Library of the user's choice (the upload
  /// Library): the Built-in Archive with Libraries, uploads allowed, and
  /// at least two [uploadLibraries]. Never in Companion Mode or on
  /// Paperless-ngx.
  bool get canChooseUploadLibrary =>
      _isPaperlessAi &&
      archiveMode == ArchiveMode.builtIn &&
      hasLibraries &&
      upload.isAvailable &&
      uploadLibraries.length >= 2;

  /// Whether the Instance can tell which files it already holds, before
  /// they are uploaded: the user may read Documents, and on Paperless-AI
  /// the Instance is 4.9.1+ (`POST /api/documents/lookup`). Paperless-ngx
  /// filters Documents by checksum (`checksum__iexact`) in every release.
  /// In Companion Mode the Paperless-ngx behind it may still refuse.
  bool get canLookUpFiles =>
      canRead && (!_isPaperlessAi || _versionAtLeast(fileLookupMinimumVersion));

  /// Whether several Documents may be downloaded as one ZIP: the user may
  /// read Documents, and on Paperless-AI the Instance is 4.8.1+
  /// (`GET /api/documents/download`). Paperless-ngx always offers it
  /// (`POST /api/documents/bulk_download/`).
  bool get canDownloadZip =>
      canRead &&
      (!_isPaperlessAi || _versionAtLeast(bulkDownloadMinimumVersion));

  /// What the user may do with Document Notes on Paperless-ngx, from the
  /// note permissions and the `notes_enabled` UI setting; unused on
  /// Paperless-AI.
  final NoteRights noteRights;

  /// Whether Document Notes may be read: on Paperless-AI the Instance
  /// supports them (Built-in Archive, 4.8.1+) and the API Key may read
  /// Documents; on Paperless-ngx see [noteRights].
  bool get canReadNotes => _isPaperlessAi
      ? archiveMode == ArchiveMode.builtIn &&
            canRead &&
            _versionAtLeast(notesMinimumVersion)
      : noteRights.read;

  bool _versionAtLeast(String minimum) => switch (instanceVersion) {
    final version? => isVersionAtLeast(version, minimum),
    null => false,
  };

  /// Whether the user may add a note to a Document belonging to [libraryId].
  /// Needs [canReadNotes], the `write` scope, and (with Libraries) write access
  /// (`editor`, `owner`, or admin) to that Library. On Paperless-ngx it
  /// needs the add right of [noteRights] and the Document's own
  /// [userCanChange] (null counts as allowed).
  bool canAddNote({int? libraryId, bool? userCanChange}) => _isPaperlessAi
      ? canReadNotes &&
            canWrite &&
            _hasLibraryAccess(uploadLibraries, libraryId)
      : noteRights.add && (userCanChange ?? true);

  /// Whether the user may delete a note for which the Instance reported
  /// [noteCanDelete]. Needs [canReadNotes], the `write` scope, and
  /// [noteCanDelete]. Paperless-ngx tells nothing per note: there it
  /// needs the delete right of [noteRights] and the Document's own
  /// [userCanChange].
  bool canDeleteNote({required bool noteCanDelete, bool? userCanChange}) =>
      _isPaperlessAi
      ? canReadNotes && canWrite && noteCanDelete
      : noteRights.delete && (userCanChange ?? true);

  /// Whether the user may change the metadata of a Document belonging to
  /// [libraryId] (title, date, correspondent, document type, tags,
  /// Library). Needs the `write` scope; in the Built-in Archive with
  /// Libraries, the user must also have write access (`editor`, `owner`,
  /// or admin) to that Library (or at least one Library when [libraryId]
  /// is null).
  ///
  /// [userCanChange] is the Document's own permission (Paperless-ngx's
  /// object permissions); null, as on Paperless-AI, counts as allowed.
  bool canEditDocument({int? libraryId, bool? userCanChange}) =>
      canWrite &&
      (userCanChange ?? true) &&
      _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether a changed file may be stored as a new version of a Document
  /// belonging to [libraryId], keeping the one before; see
  /// [canEditDocument]. Paperless-AI's Built-in Archive in every supported
  /// release; Paperless-ngx 3.0+ (2.x keeps no versions).
  bool canStoreVersion({int? libraryId, bool? userCanChange}) =>
      canEditDocument(libraryId: libraryId, userCanChange: userCanChange) &&
      (_isPaperlessAi
          ? archiveMode == ArchiveMode.builtIn
          : _versionAtLeast(paperlessNgxVersionsMinimumVersion));

  /// Whether the user may turn, remove and reorder the pages of a Document
  /// belonging to [libraryId] whose file has [mimeType]; see
  /// [canEditDocument]. On Paperless-AI the Built-in Archive of 4.8.2+
  /// edits a PDF, or the archived PDF of an Office document or e-mail
  /// ([hasArchive]); Companion Mode cannot. On Paperless-ngx 2.18+ edits
  /// a PDF original; only its owner may (the Instance tells by refusing).
  bool canEditPages({
    int? libraryId,
    bool? userCanChange,
    String? mimeType,
    bool hasArchive = false,
  }) {
    if (!canEditDocument(libraryId: libraryId, userCanChange: userCanChange)) {
      return false;
    }
    final isPdf = mimeType == 'application/pdf';
    return _isPaperlessAi
        ? archiveMode == ArchiveMode.builtIn &&
              _versionAtLeast(pageEditMinimumVersion) &&
              (isPdf || hasArchive)
        : _versionAtLeast(paperlessNgxPageEditMinimumVersion) && isPdf;
  }

  /// Whether Edit pages may split the Document into several: [canEditPages]
  /// and, on Paperless-ngx, adding Documents (`add_document`). Paperless-AI
  /// adds the parts to the Document's own Library, which [canEditPages]
  /// already lets the user change.
  bool canSplitDocument({
    int? libraryId,
    bool? userCanChange,
    String? mimeType,
    bool hasArchive = false,
  }) =>
      canEditPages(
        libraryId: libraryId,
        userCanChange: userCanChange,
        mimeType: mimeType,
        hasArchive: hasArchive,
      ) &&
      (_isPaperlessAi || upload.isAvailable);

  /// Whether splitting may move the original to the Trash: deleting the
  /// Document is allowed ([canDeleteDocument]). On Paperless-ngx only its
  /// owner may, which the Instance tells by refusing.
  bool canTrashSplitOriginal({int? libraryId, required bool? userCanChange}) =>
      canDeleteDocument(libraryId: libraryId, userCanChange: userCanChange);

  /// Whether the Document list offers Merge at all: on Paperless-AI the
  /// Built-in Archive of 4.8.2+ with the `write` scope and some Library
  /// the user may change; on Paperless-ngx (all supported versions) adding
  /// Documents (`add_document`).
  bool get canMergeDocuments => _isPaperlessAi
      ? archiveMode == ArchiveMode.builtIn &&
            _versionAtLeast(pageEditMinimumVersion) &&
            canEditDocument()
      : upload.isAvailable;

  /// Why the selected [documents] cannot be merged, or null when they can:
  /// at least two, all PDFs and, on Paperless-AI, all in one Library the
  /// user may change ([canEditDocument]).
  MergeBlocker? mergeBlocker(
    List<({int? libraryId, String? mimeType})> documents,
  ) {
    if (!canMergeDocuments) return MergeBlocker.notAllowed;
    if (documents.length < 2) return MergeBlocker.tooFew;
    if (documents.any((d) => d.mimeType != 'application/pdf')) {
      return MergeBlocker.notPdf;
    }
    if (!_isPaperlessAi) return null;
    final libraryId = documents.first.libraryId;
    if (documents.any((d) => d.libraryId != libraryId)) {
      return MergeBlocker.mixedLibraries;
    }
    return canEditDocument(libraryId: libraryId)
        ? null
        : MergeBlocker.notAllowed;
  }

  /// Whether merging may move the [originals] to the Trash: deleting each
  /// of them is allowed ([canDeleteDocument]). On Paperless-ngx only the
  /// owner of all may, which the Instance tells by refusing.
  bool canTrashMergedOriginals(
    Iterable<({int? libraryId, bool? userCanChange})> originals,
  ) => originals.every(
    (o) => canDeleteDocument(
      libraryId: o.libraryId,
      userCanChange: o.userCanChange,
    ),
  );

  /// Whether merging takes a title for the new Document: Paperless-AI.
  /// Paperless-ngx names it itself.
  bool get mergeTakesTitle => _isPaperlessAi;

  /// Whether saving edited pages replaces the original file for good:
  /// Paperless-ngx 2.x. Paperless-AI and Paperless-ngx 3.x keep the
  /// version before.
  bool get pageEditReplacesOriginal =>
      !_isPaperlessAi &&
      !_versionAtLeast(paperlessNgxPageEditKeepsOriginalVersion);

  /// Whether several Documents may be edited at once: some Document may
  /// be edited.
  bool get canBulkEdit => canBulkEditDocument();

  /// Whether the Document belonging to [libraryId] may take part in a bulk
  /// edit; see [canEditDocument] and [canBulkEdit].
  bool canBulkEditDocument({int? libraryId, bool? userCanChange}) =>
      canEditDocument(libraryId: libraryId, userCanChange: userCanChange);

  /// Whether the Instance has storage paths at all: Paperless-ngx and the
  /// Built-in Archive. Companion Mode refuses them ("Storage paths are set
  /// in Paperless-ngx"). Shown only where storage paths exist, too.
  bool get hasStoragePaths =>
      !_isPaperlessAi || archiveMode == ArchiveMode.builtIn;

  /// Whether a bulk edit may set the storage path: [canBulkEdit] and
  /// [hasStoragePaths]; on Paperless-AI the Instance is 4.11.0+, whose
  /// `POST /api/documents/bulk` takes `edit.storagePath`.
  bool get canBulkEditStoragePath =>
      canBulkEdit &&
      hasStoragePaths &&
      (!_isPaperlessAi || _versionAtLeast(bulkStoragePathMinimumVersion));

  /// Whether the Document list may be filtered by several storage paths
  /// at once: Paperless-ngx (`storage_path__id__in`). Paperless-AI's
  /// `storagePath` takes one.
  bool get filtersManyStoragePaths => !_isPaperlessAi;

  /// Whether Edit details may clear a Custom Field's value or remove the
  /// field from a Document: Paperless-ngx (`null`, or the field left out
  /// of `custom_fields`). Paperless-AI's `customFields` only sets values.
  bool get canClearCustomFields => !_isPaperlessAi;

  /// Whether the user may delete a Document belonging to [libraryId].
  /// Needs the `delete` scope; in the Built-in Archive with Libraries,
  /// the user must also have write access (`editor`, `owner`, or admin)
  /// to that Library.
  ///
  /// [userCanChange] is the Document's own permission, as in
  /// [canEditDocument]; null counts as allowed. It is required so that no
  /// caller leaves it out unnoticed. On Paperless-ngx only the owner may
  /// delete, which the Instance tells by refusing.
  bool canDeleteDocument({int? libraryId, required bool? userCanChange}) =>
      canDelete &&
      (userCanChange ?? true) &&
      _hasLibraryAccess(uploadLibraries, libraryId);

  /// Whether the Document belonging to [libraryId] can be selected in the
  /// Document list: at least one action on several Documents may take it,
  /// see [canDownloadZip], [canDeleteDocument] and [canBulkEditDocument].
  bool canSelectDocument({int? libraryId, required bool? userCanChange}) =>
      canDownloadZip ||
      canDeleteDocument(libraryId: libraryId, userCanChange: userCanChange) ||
      canBulkEditDocument(libraryId: libraryId, userCanChange: userCanChange);

  /// Whether the user may restore a trashed Document belonging to [libraryId].
  /// Needs native Trash, the `write` scope, and (with Libraries) write access
  /// (`editor`, `owner`, or admin) to that Library. On Paperless-ngx it
  /// needs `delete_document`, as the trash does.
  bool canRestoreDocument({int? libraryId}) =>
      trash.isAvailable &&
      (_isPaperlessAi
          ? canWrite && _hasLibraryAccess(uploadLibraries, libraryId)
          : canDelete);

  /// Whether the user may permanently delete a trashed Document belonging to
  /// [libraryId]. Needs native Trash, the `delete` scope, and (with Libraries)
  /// owner access (`owner`, or admin) to that Library.
  bool canPurgeDocument({int? libraryId}) =>
      trash.isAvailable &&
      canDelete &&
      _hasLibraryAccess(ownerLibraries, libraryId);

  bool _hasLibraryAccess(List<Library> allowed, int? libraryId) {
    if (!hasLibraries) return true;
    if (libraryId == null) return allowed.isNotEmpty;
    return allowed.any((l) => l.id == libraryId);
  }

  /// Archive Chat needs the `chat` scope and chat switched on; on
  /// Paperless-ngx AI switched on and `view_document`.
  final Access archiveChat;

  /// Document Chat needs only the `chat` scope; on Paperless-ngx the same as
  /// [archiveChat].
  final Access documentChat;

  /// AI suggestions for a Document's metadata, on Paperless-ngx only: AI
  /// switched on and `change_document`.
  final Access aiSuggestions;

  /// Adding Documents.
  final Access upload;

  /// The Calendar: needs the `read` scope and date recognition switched on.
  final Access calendar;

  /// The Trash: needs native Trash (Built-in Archive) and the `read` scope;
  /// on Paperless-ngx `delete_document`.
  final Access trash;

  /// Whether the Trash lists only Documents the user owns or that have no
  /// owner: Paperless-ngx.
  bool get trashListsOwnedOrUnownedOnly => !_isPaperlessAi;

  /// Whether deleting a Document moves it to a Trash, where it can be
  /// restored for a while, rather than deleting it for good: the Built-in
  /// Archive's own Trash, the Paperless-ngx Trash behind an Instance in
  /// Companion Mode, and always on Paperless-ngx. Also when the user may
  /// not open that Trash in the app.
  final bool deleteMovesToTrash;

  /// The Instance has Libraries (Built-in Archive). Library controls appear
  /// only when this is true.
  final bool hasLibraries;

  /// The Libraries the key may read.
  final List<Library> libraries;

  /// The [libraries] the user may add Documents to.
  final List<Library> uploadLibraries;

  /// The [libraries] the user owns (may permanently delete trashed Documents).
  final List<Library> ownerLibraries;
}

/// Detects the [Capabilities] of the current connection.
///
/// Null while disconnected. Detection runs on app start, after every
/// connect, after [recheck], and whenever a request of the Instance client
/// fails with a missing permission or a forbidden error.
class CapabilitiesController extends AsyncNotifier<Capabilities?> {
  @override
  Future<Capabilities?> build() async {
    // Waits for the stored credentials on app start. Only the active
    // Account and its client matter: a remembered user is no reason to
    // detect again.
    final accountId = await ref.watch(
      connectionControllerProvider.selectAsync(
        (status) => status is Connected ? status.account.id : null,
      ),
    );
    final connection = ref.watch(instanceConnectionProvider);
    if (accountId == null || connection == null) return null;

    final permissionErrors = connection.permissionErrors.listen(
      (_) => ref.invalidateSelf(),
    );
    ref.onDispose(permissionErrors.cancel);

    final capabilities = await connection.detectCapabilities();
    await ref
        .read(connectionControllerProvider.notifier)
        .rememberUser(
          accountId,
          capabilities.user,
          hasChat: capabilities.instanceType.chatIsOptional
              ? capabilities.archiveChat.isAvailable
              : null,
        );
    return capabilities;
  }

  /// Detects the Capabilities again, for example after the user changed the
  /// key's permissions on the Instance.
  Future<void> recheck() async {
    ref.invalidateSelf();
    await future;
  }
}

/// Detects the [Capabilities] of an Instance. An extension, so
/// `core/instance/` does not depend on the Capabilities derived from it.
extension DetectCapabilities on InstanceConnection {
  /// Detects what the credentials may do on the Instance, whether the
  /// connection is the active one or not, such as in the background run.
  Future<Capabilities> detectCapabilities() => switch (this) {
    PaperlessAiConnection(:final client) => _detectPaperlessAi(client),
    PaperlessNgxConnection(:final client) => _detectPaperlessNgx(client),
  };
}

/// Detects the Capabilities of a Paperless-AI Instance for [client].
Future<Capabilities> _detectPaperlessAi(InstanceClient client) async {
  final probe = ScopeProbe(client);
  final session = await InstanceAuth(client).fetchUsableSession();
  final scopes = await probe.probeScopes();

  final libraries = session.archive!.hasLibraries && scopes.read
      ? await probe.fetchLibraries()
      : const <Library>[];

  return Capabilities.derive(
    session: session,
    scopes: scopes,
    libraries: libraries,
  );
}

/// Detects the Capabilities of a Paperless-ngx Instance for [client].
///
/// A refusal is logged but not announced as a permission error:
/// [CapabilitiesController] would detect again, without end.
Future<Capabilities> _detectPaperlessNgx(PaperlessNgxClient client) async =>
    Capabilities.deriveNgx(
      await PaperlessNgxAuth(client)
          .fetchProfile(announcePermissionErrors: false),
    );

/// Reads [capabilitiesProvider] past the Capabilities it still holds of
/// the previous connection, such as the Account switched from, while
/// detection runs again and after it failed.
extension CurrentCapabilities on AsyncValue<Capabilities?> {
  /// The Capabilities of the current connection. Null while disconnected,
  /// while detecting for a new connection and after detection failed.
  ///
  /// While detection runs again on the same connection ([recheck], or a
  /// permission error), the Capabilities detected before still belong to
  /// it and stay, so screens do not fall back to "checking" meanwhile.
  ///
  /// [recheck]: CapabilitiesController.recheck
  Capabilities? get current =>
      hasError || (isLoading && !isRefreshing) ? null : value;

  /// Detection failed and is not running again.
  bool get detectionFailed => hasError && !isLoading;

  /// Detection is running (again).
  bool get detecting => isLoading;
}

/// The [Capabilities] of the current connection, app-wide. Read them with
/// [CurrentCapabilities.current].
final capabilitiesProvider =
    AsyncNotifierProvider<CapabilitiesController, Capabilities?>(
      CapabilitiesController.new,
      // Failures are shown with a "check again" action instead.
      retry: (_, _) => null,
    );
