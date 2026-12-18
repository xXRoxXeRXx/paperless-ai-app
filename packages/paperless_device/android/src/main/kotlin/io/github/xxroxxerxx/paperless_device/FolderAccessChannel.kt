package io.github.xxroxxerxx.paperless_device

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.InputStream
import java.util.concurrent.Executors

/**
 * Watched Folders through the Storage Access Framework: picks a folder
 * tree with `ACTION_OPEN_DOCUMENT_TREE` and keeps a persisted read
 * permission for it (no access to all files), lists the files below it
 * at any depth, and streams one file in chunks. Never writes, moves or
 * deletes anything. Paired with `DeviceFolderAccess` in the app's
 * lib/core/upload/folder_access.dart.
 *
 * Without an [activity] (a background engine) it cannot pick a folder;
 * everything else needs only the [context].
 */
class FolderAccessChannel(private val context: Context) : PluginRegistry.ActivityResultListener {
    /** The activity the picker opens from; null in a background engine. */
    var activity: Activity? = null

    companion object {
        const val CHANNEL = "paperless_ai/folder_access"
        const val PICK_REQUEST = 0x5AF0
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val streams = mutableMapOf<Int, InputStream>()
    private var nextHandle = 1
    private var pendingPick: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pick(call.arguments as String?, result)
                "isAccessible" -> background(result) { isAccessible(Uri.parse(call.arguments as String)) }
                "list" -> background(result) { list(Uri.parse(call.arguments as String)) }
                "open" -> background(result) { open(Uri.parse(call.arguments as String)) }
                "read" -> background(result) {
                    read(call.argument<Int>("handle")!!, call.argument<Int>("length")!!)
                }
                "close" -> background(result) { close(call.arguments as Int) }
                "release" -> background(result) { release(Uri.parse(call.arguments as String)) }
                else -> result.notImplemented()
            }
        }
    }

    /** Opens the folder picker, at the folder [initialTree] when given. */
    private fun pick(initialTree: String?, result: MethodChannel.Result) {
        val host = activity
        if (host == null || pendingPick != null) {
            result.error("PICK_UNAVAILABLE", "No folder picker now", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        if (initialTree != null) {
            try {
                val tree = Uri.parse(initialTree)
                intent.putExtra(
                    DocumentsContract.EXTRA_INITIAL_URI,
                    DocumentsContract.buildDocumentUriUsingTree(
                        tree,
                        DocumentsContract.getTreeDocumentId(tree),
                    ),
                )
            } catch (e: IllegalArgumentException) {
                // Not a tree URI: the picker opens where it likes.
            }
        }
        host.startActivityForResult(intent, PICK_REQUEST)
    }

    /** The picker's answer. */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_REQUEST) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) {
            result.success(null)
            return true
        }
        background(result) {
            context.contentResolver.takePersistableUriPermission(
                tree,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
            mapOf("uri" to tree.toString(), "name" to (displayName(tree) ?: tree.lastPathSegment ?: ""))
        }
        return true
    }

    private fun hasPermission(tree: Uri): Boolean =
        context.contentResolver.persistedUriPermissions.any { it.uri == tree && it.isReadPermission }

    private fun rootDocument(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun displayName(tree: Uri): String? =
        context.contentResolver.query(
            rootDocument(tree),
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null,
        )?.use { if (it.moveToFirst()) it.getString(0) else null }

    private fun isAccessible(tree: Uri): Boolean =
        try {
            hasPermission(tree) && displayName(tree) != null
        } catch (_: Exception) {
            false
        }

    /** Every file below [tree]; hidden entries and what lies in them are left out. */
    private fun list(tree: Uri): List<Map<String, Any>> {
        if (!isAccessible(tree)) throw IllegalStateException("not reachable")
        val files = mutableListOf<Map<String, Any>>()
        val folders = ArrayDeque<Pair<String, String>>()
        folders.add(DocumentsContract.getTreeDocumentId(tree) to "")
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        )
        while (folders.isNotEmpty()) {
            val (folderId, prefix) = folders.removeFirst()
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folderId)
            val cursor = context.contentResolver.query(children, columns, null, null, null)
                ?: throw IllegalStateException("not reachable")
            cursor.use {
                while (it.moveToNext()) {
                    val id = it.getString(0) ?: continue
                    val name = it.getString(1) ?: continue
                    if (name.startsWith(".")) continue
                    val path = if (prefix.isEmpty()) name else "$prefix/$name"
                    if (it.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR) {
                        folders.add(id to path)
                    } else {
                        files.add(
                            mapOf(
                                "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, id).toString(),
                                "path" to path,
                                "size" to (if (it.isNull(3)) 0L else it.getLong(3)),
                                "lastModified" to (if (it.isNull(4)) 0L else it.getLong(4)),
                            ),
                        )
                    }
                }
            }
        }
        return files
    }

    private fun open(document: Uri): Int {
        val stream = context.contentResolver.openInputStream(document)
            ?: throw IllegalStateException("not readable")
        val handle = nextHandle++
        streams[handle] = stream
        return handle
    }

    /** Up to [length] bytes of the stream [handle]; null at its end. */
    private fun read(handle: Int, length: Int): ByteArray? {
        val stream = streams[handle] ?: throw IllegalStateException("closed")
        val buffer = ByteArray(length)
        var filled = 0
        while (filled < length) {
            val n = stream.read(buffer, filled, length - filled)
            if (n < 0) break
            filled += n
        }
        return when (filled) {
            0 -> null
            length -> buffer
            else -> buffer.copyOf(filled)
        }
    }

    private fun close(handle: Int) {
        streams.remove(handle)?.close()
    }

    private fun release(tree: Uri) {
        if (hasPermission(tree)) {
            context.contentResolver.releasePersistableUriPermission(
                tree,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        }
    }

    /**
     * Runs [work] off the main thread and answers on it. An exception means
     * the folder or file cannot be read (`FOLDER_ACCESS`). Anything else
     * thrown, such as an [Error] from a documents provider, is answered as
     * `FOLDER_ACCESS_FAILED` with its message: uncaught on this thread it
     * would end the app without a trace in the app's log. Work without a
     * value (`close`, `release`) answers null: the message codec cannot
     * encode [Unit], and failing to on the main thread ends the app.
     */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work().takeUnless { it == Unit }
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("FOLDER_ACCESS", e.javaClass.simpleName, null) }
            } catch (e: Throwable) {
                main.post {
                    result.error("FOLDER_ACCESS_FAILED", "${e.javaClass.name}: ${e.message}", null)
                }
            }
        }
    }
}
