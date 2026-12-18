package io.github.xxroxxerxx.paperless_ai

import java.io.IOException
import java.io.InputStream
import java.io.InterruptedIOException
import java.io.OutputStream
import java.util.concurrent.ExecutionException
import java.util.concurrent.Future
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicLong

/** How often the free space is looked at while copying, in bytes. */
private const val SPACE_CHECK_BYTES = 4L * 1024 * 1024

/**
 * Copies [input] to [output], counting the bytes copied in [progress].
 * Throws an [IOException] once more than [maxBytes] arrive or a write would
 * leave less than [minFreeBytes] of [freeBytes], and an
 * [InterruptedIOException] when the thread is interrupted, so a stream
 * that never ends cannot fill the storage.
 *
 * Used by [SharedFileIntake]; kept apart so it runs in plain JVM tests.
 */
internal fun copyBounded(
    input: InputStream,
    output: OutputStream,
    maxBytes: Long,
    minFreeBytes: Long,
    freeBytes: () -> Long,
    progress: AtomicLong,
) {
    val buffer = ByteArray(64 * 1024)
    var total = 0L
    var sinceSpaceCheck = SPACE_CHECK_BYTES
    while (true) {
        if (Thread.currentThread().isInterrupted) throw InterruptedIOException()
        val read = input.read(buffer)
        if (read < 0) break
        total += read
        if (total > maxBytes) throw IOException("more than $maxBytes bytes")
        sinceSpaceCheck += read
        if (sinceSpaceCheck >= SPACE_CHECK_BYTES) {
            if (freeBytes() - read < minFreeBytes) throw IOException("storage nearly full")
            sinceSpaceCheck = 0
        }
        output.write(buffer, 0, read)
        progress.set(total)
    }
}

/**
 * The result of [future], or null when it fails, [progress] has not changed
 * for [stallMillis], or it is not done within [deadlineMillis] in all (a
 * task that trickles along). Given up, [future] is cancelled, so
 * [Future.isCancelled] tells a task given up from one that failed. A task
 * that never returns keeps its thread, but the caller goes on.
 */
internal fun <T> awaitUnlessStalled(
    future: Future<T?>,
    progress: AtomicLong,
    stallMillis: Long,
    deadlineMillis: Long = Long.MAX_VALUE,
    pollMillis: Long = 1_000,
): T? {
    val started = System.currentTimeMillis()
    var seen = progress.get()
    var since = started
    while (true) {
        try {
            return future.get(pollMillis, TimeUnit.MILLISECONDS)
        } catch (e: TimeoutException) {
            val now = progress.get()
            val time = System.currentTimeMillis()
            if (now != seen) {
                seen = now
                since = time
            }
            if (time - since >= stallMillis || time - started >= deadlineMillis) {
                future.cancel(true)
                return null
            }
        } catch (e: ExecutionException) {
            return null
        } catch (e: InterruptedException) {
            future.cancel(true)
            Thread.currentThread().interrupt()
            return null
        }
    }
}
