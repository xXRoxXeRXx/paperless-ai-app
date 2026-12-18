package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Parcelable
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.Semaphore
import java.util.concurrent.atomic.AtomicBoolean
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
 * less than [MIN_FREE_BYTES] free, a copy that makes no progress for
 * [STALL_MILLIS] or takes longer than [DEADLINE_MILLIS], files past the
 * first [MAX_FILES] of an intent, and further files of a provider that hung
 * once. A share's files are copied one after another, each guarded on a
 * thread of its own, with at most [MAX_PARALLEL_COPIES] copies at a time
 * across all shares, so a provider that hangs holds up no other share and
 * cannot pile up threads. The Dart side deletes a copy once its file is
 * staged or dropped; copies of an earlier process are deleted when the app
 * starts ([start]).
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

    /** A copy that takes longer than this in all is given up. */
    private const val DEADLINE_MILLIS = 15L * 60 * 1000

    /** Files of one intent past this many are skipped. */
    private const val MAX_FILES = 200

    /** Copies running at once, across all shares. */
    private const val MAX_PARALLEL_COPIES = 4

    private val SHARE_ACTIONS =
        setOf(Intent.ACTION_VIEW, Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)

    private val copySlots = Semaphore(MAX_PARALLEL_COPIES)

    /** Authorities of providers that hung; their files are refused. */
    private val stalledProviders: MutableSet<String> = ConcurrentHashMap.newKeySet()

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
     * intent is only neutralised: its share was handled when it came. An
     * intent whose extras cannot be read is neutralised and reported as one
     * skipped file rather than ending the app.
     */
    fun take(context: Context, intent: Intent?, receiver: Receiver, fresh: Boolean) {
        if (intent == null) return
        val uris = try {
            filesOf(intent) ?: return
        } catch (e: Exception) {
            // A malformed parcel, say (BadParcelableException).
            if (intent.action !in SHARE_ACTIONS) return
            null
        }
        intent.action = TAKEN
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!fresh || fromHistory) return
        if (uris == null) {
            receiver.deliver(mapOf("files" to emptyList<Any>(), "skipped" to 1))
            return
        }
        start(context)
        val app = context.applicationContext
        val fallbackType = intent.type
        io.execute {
            val batch = copyAll(app, uris, fallbackType)
            main.post { receiver.deliver(batch) }
        }
    }

    /** The URIs [intent] hands over, or null when it hands over no file. */
    private fun filesOf(intent: Intent): List<Uri>? {
        val uris = when (intent.action) {
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            Intent.ACTION_SEND -> listOfNotNull(streamExtra(intent))
            Intent.ACTION_SEND_MULTIPLE -> streamListExtra(intent)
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
        val files = ArrayList<Map<String, Any?>>()
        var skipped = (uris.size - MAX_FILES).coerceAtLeast(0)
        uris.take(MAX_FILES).forEachIndexed { index, uri ->
            val copy = copyGuarded(context, uri, File(folder, index.toString()), fallbackType)
            if (copy == null) skipped++ else files.add(copy)
        }
        return mapOf("files" to files, "skipped" to skipped)
    }

    /**
     * Copies [uri] into [target] on a thread of its own, once a copy slot is
     * free: its `path` and `mimeType`, or null when it is refused, fails,
     * stalls or runs past its deadline. A copy given up keeps its thread,
     * but frees its slot, and its provider is refused from then on.
     */
    private fun copyGuarded(
        context: Context,
        uri: Uri,
        target: File,
        fallbackType: String?,
    ): Map<String, Any?>? {
        val authority = uri.authority
        if (authority != null && authority in stalledProviders) return null
        copySlots.acquire()
        val freed = AtomicBoolean(false)
        val free = { if (freed.compareAndSet(false, true)) copySlots.release() }
        val progress = AtomicLong()
        val future = try {
            io.submit(
                Callable {
                    try {
                        copy(context, uri, target, progress, fallbackType)
                    } finally {
                        free()
                    }
                },
            )
        } catch (e: Exception) {
            free()
            return null
        }
        val copy = awaitUnlessStalled(future, progress, STALL_MILLIS, DEADLINE_MILLIS)
        if (copy == null) {
            if (future.isCancelled) {
                free()
                authority?.let(stalledProviders::add)
            }
            // Already gone after a failure; after a stall the copy may be
            // partial.
            target.deleteRecursively()
        }
        return copy
    }

    /**
     * Copies [uri] into [target], counting the bytes read in [progress]:
     * its `path` and `mimeType`, or null when it is refused or unreadable.
     * Every call to the provider happens here, under the stall guard.
     */
    private fun copy(
        context: Context,
        uri: Uri,
        target: File,
        progress: AtomicLong,
        fallbackType: String?,
    ): Map<String, Any?>? {
        if (!uri.scheme.equals("content", ignoreCase = true)) return null
        if (isOwnProvider(context, uri)) return null
        return try {
            val type = typeOf(context, uri, null)
            val file = File(target, nameOf(context, uri, type))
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
            mapOf("path" to file.path, "mimeType" to (type ?: fallbackType))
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

    private fun nameOf(context: Context, uri: Uri, type: String?): String {
        val reported = try {
            context.contentResolver
                .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst() && !it.isNull(0)) it.getString(0) else null }
        } catch (e: Exception) {
            null
        }
        safeSharedFileName(reported)?.let { return it }
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type)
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

    // The typed getters only from Android 14: on Android 13 they have a known
    // bug (b/232589966), which is why AndroidX IntentCompat waits for 14 too.
    // Before that, anything that is not a Uri is dropped here.

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM) as? Uri
        }

    @Suppress("DEPRECATION")
    private fun streamListExtra(intent: Intent): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                .orEmpty()
                .filterNotNull()
        } else {
            intent.getParcelableArrayListExtra<Parcelable>(Intent.EXTRA_STREAM)
                .orEmpty()
                .filterIsInstance<Uri>()
        }
}
