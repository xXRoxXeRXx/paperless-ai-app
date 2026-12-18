package io.github.xxroxxerxx.paperless_ai

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.Callable
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BoundedCopyTest {
    private val pool = Executors.newCachedThreadPool()

    @After
    fun tearDown() {
        pool.shutdownNow()
    }

    /** A stream that never ends: the bytes keep coming. */
    private class Endless : InputStream() {
        override fun read() = 0
        override fun read(b: ByteArray, off: Int, len: Int) = len
    }

    private fun copy(
        input: InputStream,
        output: ByteArrayOutputStream = ByteArrayOutputStream(),
        maxBytes: Long = 1024,
        freeBytes: Long = Long.MAX_VALUE,
        progress: AtomicLong = AtomicLong(),
    ) = copyBounded(input, output, maxBytes, minFreeBytes = 100, freeBytes = { freeBytes }, progress = progress)

    @Test
    fun copiesAStreamWithinTheLimits() {
        val data = ByteArray(1000) { it.toByte() }
        val output = ByteArrayOutputStream()
        val progress = AtomicLong()

        copy(ByteArrayInputStream(data), output, progress = progress)

        assertArrayEquals(data, output.toByteArray())
        assertEquals(1000L, progress.get())
    }

    @Test(expected = IOException::class)
    fun refusesAStreamThatNeverEnds() {
        copy(Endless(), maxBytes = 10L * 1024 * 1024)
    }

    @Test
    fun refusesAStreamLargerThanTheLimitWithoutWritingPastIt() {
        val output = ByteArrayOutputStream()
        try {
            copy(ByteArrayInputStream(ByteArray(200_000)), output, maxBytes = 100_000)
            throw AssertionError("copied a stream over the limit")
        } catch (e: IOException) {
            assertTrue(output.size() <= 100_000)
        }
    }

    @Test(expected = IOException::class)
    fun stopsBeforeTheStorageRunsFull() {
        copy(ByteArrayInputStream(ByteArray(1000)), freeBytes = 150)
    }

    @Test
    fun givesUpATaskThatMakesNoProgress() {
        val hung = CountDownLatch(1)
        val future = pool.submit(Callable<String?> { hung.await(); "late" })

        val started = System.currentTimeMillis()
        val result = awaitUnlessStalled(future, AtomicLong(), stallMillis = 200, pollMillis = 20)

        assertNull(result)
        assertTrue(future.isCancelled)
        assertTrue(System.currentTimeMillis() - started < 5_000)
    }

    @Test
    fun waitsForATaskThatKeepsMakingProgress() {
        val progress = AtomicLong()
        val future = pool.submit(Callable<String?> {
            repeat(10) {
                Thread.sleep(50)
                progress.incrementAndGet()
            }
            "done"
        })

        // Takes longer than stallMillis in all, but never stalls that long.
        assertEquals("done", awaitUnlessStalled(future, progress, stallMillis = 200, pollMillis = 20))
    }

    @Test
    fun givesUpATaskThatTricklesPastItsDeadline() {
        val progress = AtomicLong()
        val future = pool.submit(Callable<String?> {
            while (true) {
                Thread.sleep(20)
                progress.incrementAndGet()
            }
            @Suppress("UNREACHABLE_CODE")
            null
        })

        val started = System.currentTimeMillis()
        val result = awaitUnlessStalled(
            future,
            progress,
            stallMillis = 10_000,
            deadlineMillis = 300,
            pollMillis = 20,
        )

        assertNull(result)
        assertTrue(future.isCancelled)
        assertTrue(System.currentTimeMillis() - started < 5_000)
    }

    @Test
    fun answersNullForATaskThatFailsWithoutCancellingIt() {
        val future = pool.submit(Callable<String?> { throw IOException("unreadable") })

        assertNull(awaitUnlessStalled(future, AtomicLong(), stallMillis = 1_000, pollMillis = 20))
        assertFalse(future.isCancelled)
    }
}
