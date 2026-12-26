package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.os.Handler
import android.os.HandlerThread
import android.os.ParcelFileDescriptor
import android.util.Log
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Collections

internal enum class LeftoverFate { HAND_OVER, WAIT, KEEP, DELETE }

private const val ABANDONED_MILLIS = 24 * 60 * 60_000L

/** How long a file must not change to count as written: editors save in several goes. */
private const val SETTLED_MILLIS = 5 * 60_000L
private const val LEFTOVER_CHECK_MILLIS = 60_000L

/**
 * What becomes of a file an earlier process left, last changed
 * [ageMillis] ago: one the other app wrote ([written]) is never dropped.
 */
internal fun leftoverFate(closed: Boolean, written: Boolean, ageMillis: Long): LeftoverFate = when {
    closed -> LeftoverFate.HAND_OVER
    written -> if (ageMillis > SETTLED_MILLIS) LeftoverFate.HAND_OVER else LeftoverFate.WAIT
    ageMillis > ABANDONED_MILLIS -> LeftoverFate.DELETE
    else -> LeftoverFate.KEEP
}

/**
 * Files other apps are writing through [ArchiveDocumentsProvider]: new
 * ones, and changed files of Documents. Each is written to a private file
 * with a record beside it, and goes to Dart once the other app closed it.
 *
 * The other app takes a closed file for saved. So the record notes that it
 * was closed, and what a killed process left is handed over by the next one
 * ([recover]). A file closed after that process was gone has no such note:
 * it counts as written once it no longer changes.
 */
internal object ArchiveWrites {
    private const val TAG = "ArchiveWrites"
    private const val QUIET_MILLIS = 5_000L

    /** The items opened by this process, which learns when they are closed. */
    private val opened: MutableSet<String> = Collections.synchronizedSet(HashSet())

    private val closing by lazy {
        Handler(HandlerThread("archive-writes").apply { start() }.looper)
    }

    class Write(private val directory: File, val item: String, private val record: JSONObject) {
        val file = File(directory, item)
        val account: String get() = record.getString("account")

        /** The folder of a new file, or the Document a file is a change of. */
        val entry: String get() = record.getString("entry")
        val isNew: Boolean get() = !entry.startsWith("doc/")
        val name: String get() = record.getString("name")
        val mimeType: String get() = record.getString("mimeType")
        val revision: String? get() = if (record.isNull("revision")) null else record.getString("revision")

        /** The checksum of the file as it was handed out, if it was. */
        val before: String? get() = if (record.isNull("before")) null else record.getString("before")
        /** The Library of the Document a file is a change of. */
        val libraryId: Long? get() = if (record.has("libraryId")) record.getLong("libraryId") else null
        val closed: Boolean get() = record.optBoolean("closed")

        /** Whether the other app wrote something into it. */
        fun isWritten() = file.length() > 0L && (before == null || before != checksum(file))

        fun save() {
            val target = File(directory, "$item$RECORD")
            val temporary = File(directory, "$item.tmp")
            temporary.writeText(record.toString())
            if (!temporary.renameTo(target)) throw IOException("Could not keep the file")
        }

        fun markClosed() {
            record.put("closed", true)
            save()
        }

        fun delete() {
            file.delete()
            File(directory, "$item$RECORD").delete()
        }
    }

    private const val RECORD = ".json"

    private fun directory(context: Context) = File(context.filesDir, "documents_provider")

    fun newItem(): String {
        val bytes = ByteArray(12)
        SecureRandom().nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it) }
    }

    fun create(
        context: Context,
        account: String,
        entry: String,
        name: String,
        mimeType: String,
        revision: String? = null,
        content: File? = null,
        libraryId: Long? = null,
    ): Write {
        val directory = directory(context)
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("No storage")
        val record = JSONObject()
            .put("account", account)
            .put("entry", entry)
            .put("name", name)
            .put("mimeType", mimeType)
            .put("revision", revision ?: JSONObject.NULL)
            .put("before", content?.let(::checksum) ?: JSONObject.NULL)
        libraryId?.let { record.put("libraryId", it) }
        val write = Write(directory, newItem(), record)
        if (content == null) {
            write.file.createNewFile()
        } else {
            content.copyTo(write.file, overwrite = true)
        }
        write.save()
        return write
    }

    /** The new file [item] while it is still being written. */
    fun find(context: Context, account: String, item: String): Write? =
        read(directory(context), item)?.takeIf { it.account == account && it.isNew }

    private fun read(directory: File, item: String): Write? = try {
        val record = File(directory, "$item$RECORD")
        if (record.isFile) Write(directory, item, JSONObject(record.readText())) else null
    } catch (_: IOException) {
        null
    } catch (_: JSONException) {
        null
    }

    /** Opens [write] for the other app in [mode]; it is handed over once closed. */
    fun open(context: Context, write: Write, mode: Int): ParcelFileDescriptor {
        val app = context.applicationContext
        opened.add(write.item)
        return ParcelFileDescriptor.open(write.file, mode, closing) { error ->
            ArchiveListings.executor.execute { closed(app, write, error) }
        }
    }

    private fun closed(context: Context, write: Write, error: IOException?) {
        if (error is ParcelFileDescriptor.FileDescriptorDetachedException) {
            // The other app went on with a bare descriptor, so nobody says
            // when it is done: it is once the file no longer changes.
            waitUntilQuiet(write.file)
        } else if (error != null) {
            // It gave up, or crashed: half a file is no Document.
            if (!write.isNew) write.delete() else write.file.writeBytes(ByteArray(0))
            return
        }
        // Many apps create a file first and write it in a second go.
        if (write.file.length() == 0L) {
            if (!write.isNew) write.delete()
            return
        }
        if (write.before != null && write.before == checksum(write.file)) {
            write.delete()
            return
        }
        try {
            write.markClosed()
        } catch (failure: IOException) {
            Log.w(TAG, "Could not note a closed file (${failure.javaClass.simpleName})")
        }
        handOver(context, write)
    }

    private fun handOver(context: Context, write: Write) {
        val arguments = mapOf(
            "account" to write.account,
            "id" to write.entry,
            "item" to write.item,
            "path" to write.file.path,
            "name" to write.name,
            "mimeType" to write.mimeType,
            "revision" to write.revision,
            "libraryId" to write.libraryId,
        )
        try {
            val method = if (write.isNew) "queueUpload" else "saveVersion"
            val saved =
                ArchiveEngine.call(context, method, arguments, ArchiveEngine.TRANSFER_MILLIS)
            write.delete()
            ArchiveListings.changed(context, write.account)
            if (write.isNew || saved == "queued") {
                ArchiveEngine.call(
                    context,
                    "sendUploads",
                    mapOf("account" to write.account),
                    ArchiveEngine.TRANSFER_MILLIS,
                )
                ArchiveListings.changed(context, write.account)
            }
        } catch (_: ArchiveNotFound) {
            // The user signed out of the Account.
            write.delete()
        } catch (failure: IOException) {
            // Its record stays for the next process.
            Log.w(TAG, "Could not hand over a file (${failure.javaClass.simpleName})")
        }
    }

    /** Hands over what an earlier process could not, and deletes what was given up. */
    fun recover(context: Context) {
        val app = context.applicationContext
        val directory = directory(app)
        val names = directory.list() ?: return
        val now = System.currentTimeMillis()
        for (name in names) {
            val item = name.substringBefore('.')
            if (item in opened) continue
            val write = read(directory, item)
            if (write == null) {
                // A copy whose record was never finished, or half a record.
                val file = File(directory, name)
                if (now - file.lastModified() > ABANDONED_MILLIS) file.delete()
            } else if (name.endsWith(RECORD)) {
                ArchiveListings.executor.execute { recover(app, write) }
            }
        }
    }

    private fun recover(context: Context, write: Write) {
        while (write.item !in opened) {
            val age = System.currentTimeMillis() - write.file.lastModified()
            when (leftoverFate(write.closed, write.isWritten(), age)) {
                LeftoverFate.HAND_OVER -> {
                    try {
                        if (!write.closed) write.markClosed()
                    } catch (failure: IOException) {
                        Log.w(TAG, "Could not note a file (${failure.javaClass.simpleName})")
                    }
                    return handOver(context, write)
                }
                LeftoverFate.DELETE -> return write.delete()
                LeftoverFate.KEEP -> return
                LeftoverFate.WAIT -> Thread.sleep(LEFTOVER_CHECK_MILLIS)
            }
        }
    }

    /** Deletes the files of every Account that is not in [accounts]: signed out. */
    fun keepOnly(context: Context, accounts: Set<String>) {
        val directory = directory(context.applicationContext)
        for (name in directory.list() ?: return) {
            if (!name.endsWith(RECORD)) continue
            val write = read(directory, name.removeSuffix(RECORD)) ?: continue
            if (write.account !in accounts) write.delete()
        }
    }

    private fun waitUntilQuiet(file: File) {
        while (true) {
            val seen = file.length() to file.lastModified()
            Thread.sleep(QUIET_MILLIS)
            if (seen == file.length() to file.lastModified()) return
        }
    }

    private fun checksum(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
