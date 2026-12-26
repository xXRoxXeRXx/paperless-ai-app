package io.github.xxroxxerxx.paperless_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ArchiveLeftoversTest {
    private val minute = 60_000L
    private val day = 24 * 60 * minute

    @Test
    fun aWrittenFileOfAKilledProcessIsNeverDropped() {
        assertEquals(LeftoverFate.HAND_OVER, leftoverFate(closed = true, written = true, 0))
        assertEquals(LeftoverFate.WAIT, leftoverFate(closed = false, written = true, minute))
        for (age in listOf(6 * minute, 2 * day)) {
            assertEquals(LeftoverFate.HAND_OVER, leftoverFate(closed = false, written = true, age))
        }
    }

    @Test
    fun aFileNobodyWroteIsDeletedAfterADay() {
        assertEquals(LeftoverFate.KEEP, leftoverFate(closed = false, written = false, 6 * minute))
        assertEquals(LeftoverFate.DELETE, leftoverFate(closed = false, written = false, 2 * day))
    }

    @Test
    fun aSlowPageIsNotTakenForAFolderThatWasLeft() {
        // The first page took 35 s: the picker was not told of anything yet.
        assertFalse(wasLeft(now = 36_000, noticedAt = 0, askedAt = 1_000))
        // Told, asked again, and the next page takes 40 s.
        assertFalse(wasLeft(now = 80_000, noticedAt = 40_000, askedAt = 40_100))
        assertTrue(wasLeft(now = 80_000, noticedAt = 40_000, askedAt = 39_000))
    }
}
