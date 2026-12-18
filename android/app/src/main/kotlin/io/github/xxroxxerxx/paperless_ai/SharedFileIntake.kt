package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicLong

/**
 * Takes the files of share and "Open with" intents (`ACTION_SEND`,
 * `ACTION_SEND_MULTIPLE`, `ACTION_VIEW`) in place of receive_sharing_intent,
 * which on Android copies a stream to `cacheDir/<name>` with whatever name
 * the sending app's provider reports and hands `file://` paths on
 * unchanged. The plugin still serves the iOS Share Extension.
 *
 * Each intent that carries files gets an action of its own ([TAKEN]), so
 * the plugin ignores it and a recreated activity does not take it twice.
 * The system keeps the original intent, though: an activity rebuilt from
 * Recents or after the process was killed sees it again, so such an intent
 * is only neutralised, not copied again (that share was handled already).
 * Its files are copied off the main thread into [FOLDER], each into a
 * folder of its own under a name reduced to its last segment. Refused, and
 * counted as skipped: `file://` URIs, URIs of this app's own providers
 * (which this app could read on another app's behalf), streams that cannot
 * be read, a stream larger than [MAX_FILE_BYTES] or one that would leave
 * less than [MIN_FREE_BYTES] free, and a copy that makes no progress for
 * [STALL_MILLIS]. Each file is copied on a thread of its own, so a provider
 * that hangs holds up no other share. Copies of an earlier process are
 * deleted when the app starts ([start]).
 * Each batch goes to the Dart side over [CHANNEL], through the [Receiver]
 * of the activity that got the intent; batches wait until its engine
 * listens. A batch its activity can no longer take (the activity is gone)
 * goes to another engine that listens, or waits for the next one.
 *
 * Paired with `AndroidShareIntake` in lib/core/upload/share_intake.dart,
 * which takes only files inside [FOLDER].
 */
internal object SharedFileIntake {
    /** Folder under the cache directory; the Dart side uses the same name. */
    const val FOLDER = "shared_intake"

    const val CHANNEL = "paperless_ai/shared_files"

    private const val TAKEN = "io.github.xxroxxerxx.paperless_ai.action.SHARE_TAKEN"

    /** Larger shared files are refused rather than filling the storage. */
    private const val MAX_FILE_BYTES = 512L * 1024 * 1024

    /** A copy stops before it leaves less than this free on the device. */
    private const val MIN_FREE_BYTES = 200L * 1024 * 1024

    /** A copy that reads nothing for this long is given up. */
    private const val STALL_MILLIS = 60_000L

    private val io = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())

    // Touched on the main thread only.
    private val receivers = ArrayList<Receiver>()
    private val orphans = ArrayList<Map<String, Any?>>()

    /** Deletes the copies of an earlier process; copies wait for it. */
    @Volatile
    private var pruning: Future<*>? = null

    /**
     * Deletes the copies an earlier process left (what its Dart side kept
     * waiting went with it), once per process. Copies of this process may
     * still wait, behind the app lock say, so they stay. Main thread.
     */
    fun start(context: Context) {
        if (pruning != null) return
        val root = File(context.applicationContext.cacheDir, FOLDER)
        pruning = io.submit { root.listFiles()?.forEach { it.deleteRecursively() } }
    }

    /**
     * The share batches of one activity and its engine. Create one per
     * activity, [register] it with the engine and [dispose] it when the
     * activity is destroyed. Main thread only.
     */
    class Receiver : EventChannel.StreamHandler {
        private var sink: EventChannel.EventSink? = null
        private var disposed = false
        private val waiting = ArrayList<Map<String, Any?>>()

        /** Whether its engine listens now. */
        internal val listens: Boolean
            get() = !disposed && sink != null

        fun register(messenger: BinaryMessenger) {
            // A sink of an earlier engine is gone with it.
            sink = null
            if (!disposed && this !in receivers) receivers.add(this)
            EventChannel(messenger, CHANNEL).setStreamHandler(this)
        }

        override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
            sink = events
            (orphans + waiting).forEach(events::success)
            orphans.clear()
            waiting.clear()
        }

        override fun onCancel(arguments: Any?) {
            sink = null
        }

        fun dispose() {
            disposed = true
            sink = null
            receivers.remove(this)
            val left = ArrayList(waiting)
            waiting.clear()
            left.forEach(::handOn)
        }

        internal fun deliver(batch: Map<String, Any?>) {
            val events = sink
            when {
                disposed -> handOn(batch)
                events != null -> events.success(batch)
                else -> waiting.add(batch)
            }
        }
    }

    /** Gives [batch] to an engine that listens, or keeps it for the next. */
    private fun handOn(batch: Map<String, Any?>) {
        val other = receivers.firstOrNull { it.listens }
        if (other == null) orphans.add(batch) else other.deliver(batch)
    }

    /**
     * Takes over [intent] when it carries files and hands its batch to
     * [receiver]; leaves any other intent unchanged. Call before
     * receive_sharing_intent can read it. With [fresh] false (an activity
     * restored from saved state) or an intent relaunched from Recents, the
     * intent is only neutralised: its share was handled when it came.
     */
    fun take(context: Context, intent: Intent?, receiver: Receiver, fresh: Boolean) {
        val uris = filesOf(intent) ?: return
        intent!!.action = TAKEN
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!fresh || fromHistory) return
        start(context)
        val app = context.applicationContext
        val fallbackType = intent.type
        io.execute {
            val batch = copyAll(app, uris, fallbackType)
            main.post { receiver.deliver(batch) }
        }
    }

    /** The URIs [intent] hands over, or null when it hands over no file. */
    private fun filesOf(intent: Intent?): List<Uri>? {
        val uris = when (intent?.action) {
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            Intent.ACTION_SEND -> listOfNotNull(streamExtra(intent))
            Intent.ACTION_SEND_MULTIPLE -> streamListExtra(intent).orEmpty().filterNotNull()
            else -> return null
        }
        return uris.takeIf { list -> list.any { carriesFile(it) } }
    }

    private fun carriesFile(uri: Uri) =
        uri.scheme.equals("content", ignoreCase = true) ||
            uri.scheme.equals("file", ignoreCase = true)

    private fun copyAll(context: Context, uris: List<Uri>, fallbackType: String?): Map<String, Any?> {
        pruning?.get()
        val folder = File(File(context.cacheDir, FOLDER), UUID.randomUUID().toString())
        // Each file on a thread of its own: one that hangs holds up no other.
        val copies = uris.mapIndexed { index, uri ->
            val target = File(folder, index.toString())
            val progress = AtomicLong()
            Triple(target, progress, io.submit(Callable { copy(context, uri, target, progress) }))
        }
        val files = ArrayList<Map<String, Any?>>()
        var skipped = 0
        uris.forEachIndexed { index, uri ->
            val (target, progress, future) = copies[index]
            val copy = await(future, progress, target)
            if (copy == null) {
                skipped++
            } else {
                files.add(mapOf("path" to copy.path, "mimeType" to typeOf(context, uri, fallbackType)))
            }
        }
        return mapOf("files" to files, "skipped" to skipped)
    }

    /**
     * The copy [future] makes, or null when it fails or reads nothing more
     * for [STALL_MILLIS]: then its partial copy is deleted.
     */
    private fun await(future: Future<File?>, progress: AtomicLong, target: File): File? =
        awaitUnlessStalled(future, progress, STALL_MILLIS) ?: run {
            // Already gone after a failure; after a stall the copy may be
            // partial.
            target.deleteRecursively()
            null
        }

    /**
     * Copies [uri] into [target], counting the bytes read in [progress];
     * null when it is refused or unreadable.
     */
    private fun copy(context: Context, uri: Uri, target: File, progress: AtomicLong): File? {
        if (!uri.scheme.equals("content", ignoreCase = true)) return null
        if (isOwnProvider(context, uri)) return null
        return try {
            val file = File(target, nameOf(context, uri))
            if (!isInside(file, target)) return null
            target.mkdirs()
            val input = context.contentResolver.openInputStream(uri) ?: return null
            input.use { stream ->
                file.outputStream().use { output ->
                    copyBounded(
                        stream,
                        output,
                        maxBytes = MAX_FILE_BYTES,
                        minFreeBytes = MIN_FREE_BYTES,
                        freeBytes = { target.usableSpace },
                        progress = progress,
                    )
                }
            }
            file
        } catch (e: Exception) {
            // A provider that throws, refuses access, breaks off or sends too
            // much: no partial copy is left to upload.
            target.deleteRecursively()
            null
        }
    }

    /**
     * Whether [uri] belongs to a provider of this app (FileProviders of
     * plugins, for example). This app reads those without a grant, so
     * another app could name this app's private files through them.
     */
    private fun isOwnProvider(context: Context, uri: Uri): Boolean {
        val authority = uri.authority ?: return true
        // `0@<authority>` names a provider of a user; the lookup below would
        // miss it while openInputStream still opens it. A shared file never
        // needs one, so any such URI counts as refused.
        if ('@' in authority) return true
        val provider = try {
            context.packageManager.resolveContentProvider(authority, 0)
        } catch (e: Exception) {
            null
        }
        return provider?.packageName == context.packageName
    }

    private fun nameOf(context: Context, uri: Uri): String {
        val reported = try {
            context.contentResolver
                .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst() && !it.isNull(0)) it.getString(0) else null }
        } catch (e: Exception) {
            null
        }
        safeSharedFileName(reported)?.let { return it }
        val extension = MimeTypeMap.getSingleton()
            .getExtensionFromMimeType(typeOf(context, uri, null))
        return if (extension == null) "shared" else "shared.$extension"
    }

    private fun typeOf(context: Context, uri: Uri, fallback: String?): String? =
        try {
            context.contentResolver.getType(uri)
        } catch (e: Exception) {
            null
        } ?: fallback

    private fun isInside(file: File, dir: File): Boolean =
        file.canonicalPath.startsWith(dir.canonicalPath + File.separator)

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    @Suppress("DEPRECATION")
    private fun streamListExtra(intent: Intent): List<Uri?>? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }
}
