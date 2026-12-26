package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** One line of a folder, as `ArchiveChannel` sends it. */
internal class ArchiveRow(val account: String, private val map: Map<*, *>) {
    val entry = map["id"] as String
    val documentId = ArchiveDocumentId(account, entry).toString()
    val name = map["name"] as String

    /** Null for a folder. */
    val mimeType = map["mimeType"] as String?
    val modified = (map["modified"] as Number?)?.toLong()
    val libraryId = (map["libraryId"] as Number?)?.toLong()
    val canCreate = map["canCreate"] == true
    val canWrite = map["canWrite"] == true
    val canRename = map["canRename"] == true
    val canDelete = map["canDelete"] == true
}

/** Told of more, the picker asks again at once, unless it was left. */
private const val LEFT_MILLIS = 30_000L

/**
 * Whether the picker left a folder that is still loading: it was told of
 * more at [noticedAt] (0: not yet) and has not asked since. How long a page
 * takes says nothing. All in elapsed time.
 */
internal fun wasLeft(now: Long, noticedAt: Long, askedAt: Long): Boolean =
    noticedAt != 0L && askedAt < noticedAt && now - noticedAt > LEFT_MILLIS

/**
 * Folders and searches being loaded page by page. The picker gets what is
 * there and is told through the folder's Uri when more is, so a slow
 * Instance never blocks it.
 */
internal object ArchiveListings {
    private const val FRESH_MILLIS = 30_000L
    private const val FAILED_FRESH_MILLIS = 5_000L
    private const val MAX_KEPT = 24

    /** The picker reads the whole folder anew each time it is told of more. */
    private const val MAX_NOTICE_GAP_MILLIS = 5_000L


    /** The first page often comes this fast, and then needs no second look. */
    private const val FIRST_PAGE_MILLIS = 1_000L

    /** The picker may start to listen only after the last page came. */
    private const val SECOND_NOTICE_MILLIS = 700L

    val executor: ExecutorService = Executors.newCachedThreadPool()

    private val listings = LinkedHashMap<Uri, Listing>(16, 0.75f, true)

    class Listing(val account: String) {
        val firstPage = CountDownLatch(1)

        // Guarded by this.
        val rows = LinkedHashMap<String, ArchiveRow>()
        var loading = true
        var notice: String? = null
        var error: String? = null
        var failed = false
        private val startedAt = SystemClock.elapsedRealtime()
        var endedAt = 0L

        /** When the picker last asked for it. */
        @Volatile
        var askedAt = startedAt

        @Synchronized
        fun isStale(): Boolean {
            if (loading) return false
            // What took long to load is not loaded again so soon.
            val fresh = if (failed) FAILED_FRESH_MILLIS else maxOf(FRESH_MILLIS, 2 * (endedAt - startedAt))
            return SystemClock.elapsedRealtime() - endedAt > fresh
        }
    }

    /**
     * The listing shown under [uri], loading it with [method] and
     * [arguments] when there is none that is still fresh.
     */
    fun of(
        context: Context,
        uri: Uri,
        account: String,
        method: String,
        arguments: Map<String, Any?>,
    ): Listing {
        val app = context.applicationContext
        val listing = synchronized(listings) {
            listings[uri]?.takeUnless { it.isStale() }?.let { return@synchronized it }
            val started = Listing(account)
            listings[uri] = started
            if (listings.size > MAX_KEPT) listings.remove(listings.keys.first())
            executor.execute { load(app, uri, started, method, arguments) }
            started
        }
        listing.askedAt = SystemClock.elapsedRealtime()
        listing.firstPage.await(FIRST_PAGE_MILLIS, TimeUnit.MILLISECONDS)
        return listing
    }

    private fun isCurrent(uri: Uri, listing: Listing) =
        synchronized(listings) { listings[uri] === listing }

    private fun load(
        context: Context,
        uri: Uri,
        listing: Listing,
        method: String,
        arguments: Map<String, Any?>,
    ) {
        var cursor: String? = null
        var noticedAt = 0L
        try {
            while (true) {
                val page = ArchiveEngine.call(
                    context,
                    method,
                    arguments + ("cursor" to cursor),
                ) as Map<*, *>
                cursor = page["cursor"] as String?
                val more = synchronized(listing) {
                    val before = listing.rows.size
                    for (entry in page["entries"] as List<*>) {
                        val row = ArchiveRow(listing.account, entry as Map<*, *>)
                        listing.rows[row.documentId] = row
                    }
                    listing.notice = page["notice"] as String?
                    // A page without anything new would go on for ever.
                    cursor != null && listing.rows.size > before
                }
                // Left, changed or signed out meanwhile: nobody looks at it.
                if (!more || !isCurrent(uri, listing)) break
                listing.firstPage.countDown()
                val now = SystemClock.elapsedRealtime()
                if (wasLeft(now, noticedAt, listing.askedAt)) {
                    // Nobody waits for the rest; it loads anew when opened again.
                    synchronized(listings) { if (listings[uri] === listing) listings.remove(uri) }
                    break
                }
                val gap = minOf(listing.rows.size / 2L, MAX_NOTICE_GAP_MILLIS)
                if (now - noticedAt >= gap) {
                    noticedAt = now
                    context.contentResolver.notifyChange(uri, null)
                }
            }
            end(listing)
        } catch (error: IOException) {
            end(listing, error)
        } catch (error: RuntimeException) {
            end(listing, error)
        }
        listing.firstPage.countDown()
        context.contentResolver.notifyChange(uri, null)
        Thread.sleep(SECOND_NOTICE_MILLIS)
        context.contentResolver.notifyChange(uri, null)
    }

    private fun end(listing: Listing, error: Exception? = null) = synchronized(listing) {
        listing.loading = false
        listing.failed = error != null
        listing.error = (error as? ArchiveFailure)?.message
        listing.endedAt = SystemClock.elapsedRealtime()
    }

    /** The row [documentId] of a listing loaded a moment ago. */
    fun row(documentId: String): ArchiveRow? {
        val all = synchronized(listings) { ArrayList(listings.values) }
        return all.firstNotNullOfOrNull { listing ->
            if (listing.isStale()) null else synchronized(listing) { listing.rows[documentId] }
        }
    }

    /** A Document of [account] changed: its folders load again. */
    fun changed(context: Context, account: String) {
        val uris = synchronized(listings) {
            val gone = listings.filterValues { it.account == account }.keys.toList()
            gone.forEach { listings.remove(it) }
            gone
        }
        for (uri in uris) context.contentResolver.notifyChange(uri, null)
    }

    fun clear() = synchronized(listings) { listings.clear() }
}
