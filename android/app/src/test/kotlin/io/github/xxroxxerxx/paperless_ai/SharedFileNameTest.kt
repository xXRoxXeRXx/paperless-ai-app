package io.github.xxroxxerxx.paperless_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
    fun keepsTheEndOfALongName() {
        val name = "a".repeat(300) + ".pdf"
        val safe = safeSharedFileName(name)!!
        assertEquals(120, safe.length)
        assertEquals(true, safe.endsWith(".pdf"))
    }
}
