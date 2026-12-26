package io.github.xxroxxerxx.paperless_ai

import android.app.AuthenticationRequiredException
import android.app.PendingIntent
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Point
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.DocumentsContract.Root
import android.provider.DocumentsProvider
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException

/**
 * The archive of every Account in Android's file picker (ADR 0010), so
 * other apps can attach, save and change Documents. Only the system's
 * picker may browse it (MANAGE_DOCUMENTS); another app gets what the user
 * picks there.
 *
 * It answers on binder threads: the locations from [ArchiveProviderState],
 * everything else through [ArchiveEngine]. Browsing asks for the app lock
 * first ([ArchiveLock]); a file already picked stays readable for the app
 * that got it.
 */
class ArchiveDocumentsProvider : DocumentsProvider() {
    private val app: Context get() = context!!.applicationContext

    override fun onCreate(): Boolean {
        val context = context ?: return false
        ArchiveListings.executor.execute { ArchiveWrites.recover(context) }
        return true
    }

    // Locations

    override fun queryRoots(projection: Array<out String>?): Cursor {
        val cursor = MatrixCursor(projection ?: ROOT_COLUMNS)
        val state = ArchiveProviderState.read(app)
        val mimeTypes = state.mimeTypes.joinToString("\n")
        for (root in state.roots) {
            var flags = Root.FLAG_SUPPORTS_SEARCH or Root.FLAG_SUPPORTS_RECENTS
            if (root.canCreate) flags = flags or Root.FLAG_SUPPORTS_CREATE
            cursor.newRow()
                .add(Root.COLUMN_ROOT_ID, root.account)
                .add(Root.COLUMN_DOCUMENT_ID, ArchiveDocumentId.root(root.account).toString())
                .add(Root.COLUMN_TITLE, appName())
                .add(Root.COLUMN_SUMMARY, root.summary)
                .add(Root.COLUMN_ICON, R.mipmap.ic_launcher)
                .add(Root.COLUMN_MIME_TYPES, mimeTypes)
                .add(Root.COLUMN_FLAGS, flags)
        }
        cursor.setNotificationUri(
            app.contentResolver,
            DocumentsContract.buildRootsUri(authority(app)),
        )
        return cursor
    }

    private fun appName() = app.applicationInfo.loadLabel(app.packageManager).toString()

    // Folders

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        queryArgs: Bundle?,
    ): Cursor {
        val cursor = super.queryChildDocuments(parentDocumentId, projection, queryArgs)
        // Folders of tags and the like are best by name, as the picker sorts them.
        if (parse(parentDocumentId).keepsOrder) keepOrder(cursor, queryArgs)
        return cursor
    }

    override fun querySearchDocuments(
        rootId: String,
        projection: Array<out String>?,
        queryArgs: Bundle,
    ): Cursor? {
        val cursor = super.querySearchDocuments(rootId, projection, queryArgs)
        if (cursor != null) keepOrder(cursor, queryArgs)
        return cursor
    }

    /**
     * Keeps the order of the app (newest Document first) where the picker
     * would sort by name, its default. Each page would else spread among
     * the ones before while a folder loads. The default cannot be told from
     * "Name (A to Z)"; any other choice is left to the picker, which sorts
     * a cursor itself unless its extras name the columns it is sorted by.
     */
    private fun keepOrder(cursor: Cursor, queryArgs: Bundle?) {
        if (cursor !is ListingCursor) return
        val column = queryArgs?.getStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS)?.firstOrNull()
        val descending = queryArgs?.getInt(ContentResolver.QUERY_ARG_SORT_DIRECTION) ==
            ContentResolver.QUERY_SORT_DIRECTION_DESCENDING
        if (column == null || (column == Document.COLUMN_DISPLAY_NAME && !descending)) {
            cursor.state.putStringArray(
                ContentResolver.QUERY_ARG_SORT_COLUMNS,
                arrayOf(Document.COLUMN_LAST_MODIFIED),
            )
        }
    }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        val id = parse(parentDocumentId)
        requireUnlocked()
        return listing(
            DocumentsContract.buildChildDocumentsUri(authority(app), parentDocumentId),
            id.account,
            "list",
            mapOf("account" to id.account, "id" to id.entry),
            projection,
        )
    }

    override fun querySearchDocuments(
        rootId: String,
        query: String,
        projection: Array<out String>?,
    ): Cursor {
        val account = parse(ArchiveDocumentId.root(rootId).toString()).account
        requireUnlocked()
        return listing(
            DocumentsContract.buildSearchDocumentsUri(authority(app), rootId, query),
            account,
            "search",
            mapOf("account" to account, "text" to query),
            projection,
        )
    }

    /** Empty while locked: the picker opens with it, before a location is chosen. */
    override fun queryRecentDocuments(rootId: String, projection: Array<out String>?): Cursor {
        val account = parse(ArchiveDocumentId.root(rootId).toString()).account
        if (!ArchiveLock.tryUse(app, ArchiveProviderState.read(app))) {
            return MatrixCursor(projection ?: DOCUMENT_COLUMNS)
        }
        return listing(
            DocumentsContract.buildRecentDocumentsUri(authority(app), rootId),
            account,
            "recent",
            mapOf("account" to account),
            projection,
        )
    }

    private fun listing(
        uri: Uri,
        account: String,
        method: String,
        arguments: Map<String, Any?>,
        projection: Array<out String>?,
    ): Cursor {
        val listing = ArchiveListings.of(app, uri, account, method, arguments)
        val cursor = ListingCursor(projection ?: DOCUMENT_COLUMNS)
        synchronized(listing) {
            for (row in listing.rows.values) cursor.add(row)
            cursor.state = Bundle().apply {
                putBoolean(DocumentsContract.EXTRA_LOADING, listing.loading)
                listing.notice?.let { putString(DocumentsContract.EXTRA_INFO, it) }
                listing.error?.let { putString(DocumentsContract.EXTRA_ERROR, it) }
            }
        }
        cursor.setNotificationUri(app.contentResolver, uri)
        return cursor
    }

    /** A cursor that tells the picker whether more is coming or it failed. */
    private class ListingCursor(columns: Array<out String>) : MatrixCursor(columns) {
        var state: Bundle = Bundle.EMPTY

        override fun getExtras(): Bundle = state
    }

    private fun MatrixCursor.add(row: ArchiveRow) {
        var flags = 0
        if (row.canCreate) flags = flags or Document.FLAG_DIR_SUPPORTS_CREATE
        if (row.canWrite) flags = flags or Document.FLAG_SUPPORTS_WRITE
        if (row.canRename) flags = flags or Document.FLAG_SUPPORTS_RENAME
        if (row.canDelete) flags = flags or Document.FLAG_SUPPORTS_DELETE
        if (row.mimeType != null) flags = flags or Document.FLAG_SUPPORTS_THUMBNAIL
        newRow()
            .add(Document.COLUMN_DOCUMENT_ID, row.documentId)
            .add(Document.COLUMN_DISPLAY_NAME, row.name)
            .add(Document.COLUMN_MIME_TYPE, row.mimeType ?: Document.MIME_TYPE_DIR)
            .add(Document.COLUMN_LAST_MODIFIED, row.modified)
            .add(Document.COLUMN_FLAGS, flags)
            // Unknown until the file is read.
            .add(Document.COLUMN_SIZE, null)
    }

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor {
        val id = parse(documentId)
        val cursor = MatrixCursor(projection ?: DOCUMENT_COLUMNS)
        val item = id.uploadItem
        if (id.entry == ArchiveDocumentId.ROOT) {
            // Known without the Instance: every location starts here.
            // The user may have signed out of the Account since it was parsed.
            val root = ArchiveProviderState.read(app).roots
                .firstOrNull { it.account == id.account }
                ?: throw FileNotFoundException("Not found")
            cursor.newRow()
                .add(Document.COLUMN_DOCUMENT_ID, documentId)
                .add(Document.COLUMN_DISPLAY_NAME, appName())
                .add(Document.COLUMN_MIME_TYPE, Document.MIME_TYPE_DIR)
                .add(
                    Document.COLUMN_FLAGS,
                    if (root.canCreate) Document.FLAG_DIR_SUPPORTS_CREATE else 0,
                )
        } else if (item == null) {
            cursor.add(row(id))
        } else {
            val write = ArchiveWrites.find(app, id.account, item)
            if (write != null) {
                cursor.addSaved(
                    documentId,
                    write.name,
                    write.mimeType,
                    write.file,
                    Document.FLAG_SUPPORTS_WRITE or Document.FLAG_SUPPORTS_DELETE,
                )
            } else {
                val saved = savedFile(id.account, item)
                val stored = saved["id"] as String?
                if (stored != null) {
                    val row = row(ArchiveDocumentId(id.account, stored))
                    cursor.newRow()
                        // The id the other app was given stays its id.
                        .add(Document.COLUMN_DOCUMENT_ID, documentId)
                        .add(Document.COLUMN_DISPLAY_NAME, row.name)
                        .add(Document.COLUMN_MIME_TYPE, row.mimeType)
                        .add(Document.COLUMN_LAST_MODIFIED, row.modified)
                        .add(Document.COLUMN_FLAGS, 0)
                } else {
                    cursor.addSaved(
                        documentId,
                        saved["name"] as String,
                        saved["mimeType"] as String,
                        File(saved["path"] as String),
                        0,
                    )
                }
            }
        }
        return cursor
    }

    private fun MatrixCursor.addSaved(
        documentId: String,
        name: String,
        mimeType: String,
        file: File,
        flags: Int,
    ) {
        newRow()
            .add(Document.COLUMN_DOCUMENT_ID, documentId)
            .add(Document.COLUMN_DISPLAY_NAME, name)
            .add(Document.COLUMN_MIME_TYPE, mimeType)
            .add(Document.COLUMN_LAST_MODIFIED, file.lastModified())
            .add(Document.COLUMN_SIZE, file.length())
            .add(Document.COLUMN_FLAGS, flags)
    }

    private fun row(id: ArchiveDocumentId): ArchiveRow =
        ArchiveListings.row(id.toString())
            ?: ArchiveRow(id.account, ask("entry", id) as Map<*, *>)

    @Suppress("UNCHECKED_CAST")
    private fun savedFile(account: String, item: String) = ask(
        "savedFile",
        mapOf("account" to account, "item" to item),
    ) as Map<String, Any?>

    // Files

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?,
    ): ParcelFileDescriptor {
        var id = parse(documentId)
        val flags = ParcelFileDescriptor.parseMode(mode)
        val writes = flags and ParcelFileDescriptor.MODE_WRITE_ONLY != 0
        id.uploadItem?.let { item ->
            ArchiveWrites.find(app, id.account, item)?.let { write ->
                // Closed and being handed over: it can no longer be changed.
                if (writes && write.closed) throw FileNotFoundException("The file is being uploaded")
                return if (writes) {
                    ArchiveWrites.open(app, write, flags)
                } else {
                    ParcelFileDescriptor.open(write.file, flags)
                }
            }
            val saved = savedFile(id.account, item)
            val stored = saved["id"] as String?
            if (stored == null) {
                // On its way to the Instance: it can no longer be changed.
                if (writes) throw FileNotFoundException("The file is being uploaded")
                return ParcelFileDescriptor.open(File(saved["path"] as String), flags)
            }
            id = ArchiveDocumentId(id.account, stored)
        }
        if (!id.isDocument) throw FileNotFoundException("Not a file")
        return if (writes) openToChange(id, flags, signal) else openToRead(id, signal)
    }

    private fun openToRead(id: ArchiveDocumentId, signal: CancellationSignal?): ParcelFileDescriptor {
        val opened = ask(
            "open",
            mapOf("account" to id.account, "id" to id.entry, "mimeType" to row(id).mimeType),
            signal,
            ArchiveEngine.TRANSFER_MILLIS,
        ) as Map<*, *>
        return openOnce(File(opened["path"] as String))
    }

    /** Opens [file] and deletes it: it lives on until the last reader closes it. */
    private fun openOnce(file: File): ParcelFileDescriptor = try {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    } finally {
        file.delete()
    }

    private fun openToChange(
        id: ArchiveDocumentId,
        flags: Int,
        signal: CancellationSignal?,
    ): ParcelFileDescriptor {
        val row = row(id)
        if (!row.canWrite) throw FileNotFoundException("The Document cannot be changed")
        val replaces = flags and ParcelFileDescriptor.MODE_TRUNCATE != 0
        val write = if (replaces) {
            val revision = ask("revision", id) as String?
            keep {
                ArchiveWrites.create(
                    app,
                    id.account,
                    id.entry,
                    row.name,
                    row.mimeType!!,
                    revision,
                    libraryId = row.libraryId,
                )
            }
        } else {
            val opened = ask(
                "open",
                mapOf(
                    "account" to id.account,
                    "id" to id.entry,
                    "mimeType" to row.mimeType,
                    "forWriting" to true,
                ),
                signal,
                ArchiveEngine.TRANSFER_MILLIS,
            ) as Map<*, *>
            val content = File(opened["path"] as String)
            try {
                keep {
                    ArchiveWrites.create(
                        app,
                        id.account,
                        id.entry,
                        row.name,
                        opened["mimeType"] as String,
                        opened["revision"] as String?,
                        content,
                        row.libraryId,
                    )
                }
            } finally {
                content.delete()
            }
        }
        return ArchiveWrites.open(app, write, flags)
    }

    override fun openDocumentThumbnail(
        documentId: String,
        sizeHint: Point?,
        signal: CancellationSignal?,
    ): AssetFileDescriptor {
        val id = parse(documentId)
        if (!id.isDocument || !ArchiveLock.tryUse(app, ArchiveProviderState.read(app))) {
            throw FileNotFoundException("No thumbnail")
        }
        val path = ask("thumbnail", mapOf("account" to id.account, "id" to id.entry), signal)
        return AssetFileDescriptor(
            openOnce(File(path as String)),
            0,
            AssetFileDescriptor.UNKNOWN_LENGTH,
        )
    }

    // Changes

    override fun createDocument(
        parentDocumentId: String,
        mimeType: String,
        displayName: String,
    ): String {
        val parent = parse(parentDocumentId)
        requireUnlocked()
        if (!parent.takesFiles) throw FileNotFoundException("Files cannot be saved here")
        val types = MimeTypeMap.getSingleton()
        val name = savedFileName(displayName, types.getExtensionFromMimeType(mimeType)) {
            types.getMimeTypeFromExtension(it) == mimeType
        } ?: throw FileNotFoundException("Not a usable name")
        // What the picker offers the location for, asked again here.
        if (ArchiveProviderState.read(app).mimeTypes.none { matches(it, mimeType) }) {
            throw FileNotFoundException("The archive does not take this type")
        }
        val write = keep { ArchiveWrites.create(app, parent.account, parent.entry, name, mimeType) }
        return ArchiveDocumentId.upload(parent.account, write.item).toString()
    }

    private fun matches(filter: String, mimeType: String) =
        if (filter.endsWith("/*")) {
            mimeType.startsWith(filter.dropLast(1))
        } else {
            filter == mimeType
        }

    /** The id stays, so nothing is returned. */
    override fun renameDocument(documentId: String, displayName: String): String? {
        val id = parse(documentId)
        requireUnlocked()
        if (!id.isDocument) throw FileNotFoundException("Only Documents can be renamed")
        ask("rename", mapOf("account" to id.account, "id" to id.entry, "name" to displayName))
        ArchiveListings.changed(app, id.account)
        return null
    }

    override fun deleteDocument(documentId: String) {
        val id = parse(documentId)
        val item = id.uploadItem
        if (item != null) {
            // Another app gives up a file it was saving.
            val write = ArchiveWrites.find(app, id.account, item)?.takeUnless { it.closed }
                ?: throw FileNotFoundException("The file is being uploaded")
            write.delete()
            return
        }
        requireUnlocked()
        if (!id.isDocument) throw FileNotFoundException("Only Documents can be deleted")
        ask("delete", id)
        revokeDocumentPermission(documentId)
        ArchiveListings.changed(app, id.account)
    }

    // Helpers

    /** The entry [documentId] names, of an Account still signed in. */
    private fun parse(documentId: String): ArchiveDocumentId {
        val id = ArchiveDocumentId.parse(documentId)
        if (id == null || !ArchiveProviderState.read(app).hasAccount(id.account)) {
            throw FileNotFoundException("Not found")
        }
        return id
    }

    /** Lets the picker show its "unlock" button while the app lock holds. */
    private fun requireUnlocked() {
        val state = ArchiveProviderState.read(app)
        if (ArchiveLock.tryUse(app, state)) return
        throw AuthenticationRequiredException(
            SecurityException(state.unlockText),
            PendingIntent.getActivity(
                app,
                0,
                Intent(app, ArchiveUnlockActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            ),
        )
    }

    private fun ask(method: String, id: ArchiveDocumentId) =
        ask(method, mapOf("account" to id.account, "id" to id.entry))

    private fun ask(
        method: String,
        arguments: Map<String, Any?>,
        signal: CancellationSignal? = null,
        timeoutMillis: Long = ArchiveEngine.REQUEST_MILLIS,
    ): Any? = keep { ArchiveEngine.call(app, method, arguments, timeoutMillis, signal) }

    /** Other apps can only be told of a missing file. */
    private fun <T> keep(action: () -> T): T = try {
        action()
    } catch (error: FileNotFoundException) {
        throw error
    } catch (error: IOException) {
        throw FileNotFoundException(error.message ?: "Not available").apply { initCause(error) }
    }

    internal companion object {
        /** Other apps keep Uris with it, so it never changes. */
        fun authority(context: Context) = "${context.packageName}.documents"

        private val ROOT_COLUMNS = arrayOf(
            Root.COLUMN_ROOT_ID,
            Root.COLUMN_DOCUMENT_ID,
            Root.COLUMN_TITLE,
            Root.COLUMN_SUMMARY,
            Root.COLUMN_ICON,
            Root.COLUMN_MIME_TYPES,
            Root.COLUMN_FLAGS,
        )

        private val DOCUMENT_COLUMNS = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_LAST_MODIFIED,
            Document.COLUMN_FLAGS,
            Document.COLUMN_SIZE,
        )
    }
}
