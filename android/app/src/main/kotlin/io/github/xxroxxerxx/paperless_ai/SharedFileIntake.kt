package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.util.UUID

/**
 * Copies the files of a share or an "Open with" intent into the app's own
 * share folder before receive_sharing_intent handles the intent, and points
 * the intent at those copies.
 *
 * The plugin would otherwise copy a `content://` stream to
 * `cacheDir/<name>` with the name the sending app's provider reports, so a
 * name such as `../files/x` would write outside the cache, and it would hand
 * a `file://` path on unchanged, so another app could make this app upload
 * its own private files. Here the provider is asked for the name once, the
 * name loses any folder part, and every copy goes to a folder of its own
 * under [FOLDER]. A `file://` URI is kept only when it already points into
 * [FOLDER] (an intent this class rewrote earlier, seen again after the
 * activity was recreated). A file that cannot be copied becomes a path that
 * does not exist, which the app reports as unreadable.
 *
 * Paired with `DeviceShareIntake` in lib/core/upload/share_intake.dart,
 * which takes only files inside [FOLDER].
 */
internal object SharedFileIntake {
    /** Folder under the cache directory; the Dart side uses the same name. */
    const val FOLDER = "shared_intake"

    /** Copies older than this are deleted when the next share arrives. */
    private const val KEEP_MILLIS = 24L * 60 * 60 * 1000

    private const val MAX_NAME_LENGTH = 120

    /** Rewrites [intent] in place; leaves any other intent unchanged. */
    fun prepare(context: Context, intent: Intent?) {
        if (intent == null) return
        when (intent.action) {
            Intent.ACTION_VIEW -> {
                val data = intent.data ?: return
                if (!carriesFile(data)) return
                intent.setDataAndType(Batch(context).copy(data), intent.type)
                intent.clipData = null
            }
            Intent.ACTION_SEND -> {
                val stream = streamExtra(intent) ?: return
                if (!carriesFile(stream)) return
                intent.putExtra(Intent.EXTRA_STREAM, Batch(context).copy(stream))
                intent.clipData = null
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val streams = streamListExtra(intent) ?: return
                if (streams.none { carriesFile(it) }) return
                val batch = Batch(context)
                val copies = ArrayList(streams.map { if (carriesFile(it)) batch.copy(it) else it })
                intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, copies)
                intent.clipData = null
            }
        }
    }

    private fun carriesFile(uri: Uri?) =
        uri?.scheme.equals("content", ignoreCase = true) ||
            uri?.scheme.equals("file", ignoreCase = true)

    /**
     * The last path segment of [reported], without control characters, or
     * null when nothing usable is left.
     */
    internal fun safeName(reported: String?): String? {
        val name = reported
            ?.substringAfterLast('/')
            ?.substringAfterLast('\\')
            ?.filter { it >= ' ' && it != '\u007f' }
            ?.trim()
            ?.takeLast(MAX_NAME_LENGTH)
        return if (name.isNullOrEmpty() || name == "." || name == "..") null else name
    }

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    @Suppress("DEPRECATION")
    private fun streamListExtra(intent: Intent): List<Uri>? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }

    /** The copies of one intent, each in a folder of its own. */
    private class Batch(private val context: Context) {
        private val root = File(context.cacheDir, FOLDER)
        private val folder = File(root, UUID.randomUUID().toString())
        private var count = 0

        init {
            pruneOld()
        }

        fun copy(uri: Uri): Uri {
            val target = File(folder, (count++).toString())
            return try {
                if (uri.scheme.equals("file", ignoreCase = true)) {
                    return if (isInside(File(uri.path ?: ""), root)) uri else missing(target)
                }
                val file = File(target, nameOf(uri))
                if (!isInside(file, target)) return missing(target)
                target.mkdirs()
                val input = context.contentResolver.openInputStream(uri)
                    ?: return missing(target)
                input.use { stream -> file.outputStream().use { stream.copyTo(it) } }
                Uri.fromFile(file)
            } catch (e: Exception) {
                // A provider that throws, refuses access or breaks off: no
                // partial copy is left to upload.
                target.deleteRecursively()
                missing(target)
            }
        }

        private fun nameOf(uri: Uri): String {
            val reported = try {
                context.contentResolver
                    .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst() && !it.isNull(0)) it.getString(0) else null }
            } catch (e: Exception) {
                null
            }
            safeName(reported)?.let { return it }
            val type = try {
                context.contentResolver.getType(uri)
            } catch (e: Exception) {
                null
            }
            val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type)
            return if (extension == null) "shared" else "shared.$extension"
        }

        /** A path in the share folder that does not exist. */
        private fun missing(target: File) = Uri.fromFile(File(target, "unreadable"))

        private fun pruneOld() {
            val cutoff = System.currentTimeMillis() - KEEP_MILLIS
            root.listFiles()?.forEach { if (it.lastModified() < cutoff) it.deleteRecursively() }
        }

        private fun isInside(file: File, dir: File): Boolean {
            val base = dir.canonicalPath + File.separator
            return file.canonicalPath.startsWith(base)
        }
    }
}
