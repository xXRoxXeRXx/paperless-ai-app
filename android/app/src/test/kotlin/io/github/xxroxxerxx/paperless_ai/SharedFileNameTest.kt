package io.github.xxroxxerxx.paperless_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SharedFileNameTest {
    @Test
    fun keepsAPlainName() {
        assertEquals("Invoice 2026.pdf", safeSharedFileName("Invoice 2026.pdf"))
        assertEquals("Rechnung.pdf", safeSharedFileName("  Rechnung.pdf  "))
    }

    @Test
    fun dropsEveryFolderPartOfATraversalName() {
        assertEquals(
            "FlutterSharedPreferences.preferences_pb",
            safeSharedFileName("../files/datastore/FlutterSharedPreferences.preferences_pb"),
        )
        assertEquals("x.xml", safeSharedFileName("..\\..\\shared_prefs\\x.xml"))
        assertEquals("passwd", safeSharedFileName("/etc/passwd"))
    }

    @Test
    fun refusesNamesThatLeadNowhereOrOut() {
        for (name in listOf(null, "", "   ", ".", "..", "../", "a/..", "dir/", "\u0000\u001f")) {
            assertNull("for <$name>", safeSharedFileName(name))
        }
    }

    @Test
    fun dropsControlCharacters() {
        assertEquals("Invoice.pdf", safeSharedFileName("Inv\u0000oice\n.pdf\u007f"))
    }

    @Test
    fun shortensALongNameToTheFileSystemLimitKeepingItsExtension() {
        val safe = safeSharedFileName("a".repeat(300) + ".pdf")!!
        assertEquals(255, bytes(safe))
        assertTrue(safe.startsWith("aaaa"))
        assertTrue(safe.endsWith(".pdf"))
    }

    @Test
    fun shortensANonLatinNameByItsBytesNotItsCharacters() {
        // 100 Chinese characters are 300 bytes in UTF-8.
        val safe = safeSharedFileName("发".repeat(100) + ".pdf")!!
        assertTrue(bytes(safe) <= 255)
        assertEquals("发".repeat(83) + ".pdf", safe)
    }

    @Test
    fun neverCutsAnEmojiInHalf() {
        // Each emoji is a surrogate pair of 4 bytes.
        val safe = safeSharedFileName("\uD83D\uDCC4".repeat(80) + ".pdf")!!
        assertTrue(bytes(safe) <= 255)
        assertEquals("\uD83D\uDCC4".repeat(62) + ".pdf", safe)
    }

    @Test
    fun dropsAStrayHalfOfAnEmoji() {
        assertEquals("Invoice.pdf", safeSharedFileName("\uD83DInvoice\uDCC4.pdf"))
    }

    @Test
    fun keepsAShortNameAsItIs() {
        assertEquals("发票.pdf", safeSharedFileName("发票.pdf"))
    }

    private fun bytes(name: String) = name.toByteArray(Charsets.UTF_8).size
}
