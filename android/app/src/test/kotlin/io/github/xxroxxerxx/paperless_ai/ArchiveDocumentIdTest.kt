package io.github.xxroxxerxx.paperless_ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ArchiveDocumentIdTest {
    private val item = "0123456789abcdef01234567"

    @Test
    fun readsBackWhatItWrites() {
        for (text in listOf(
            "default/root", "a1b2/all", "a1b2/doc/42", "a1b2/tag/7/2", "a1b2/up/$item",
        )) {
            assertEquals(text, ArchiveDocumentId.parse(text).toString())
        }
    }

    @Test
    fun refusesAnythingElse() {
        for (text in listOf(
            null, "", "/", "root", "/root", "a1b2/", "a1b2/doc/", "a1b2/doc/-1", "a1b2/doc/1/2/3",
            "a1b2/doc/../1", "../x/root", "A1/root", "a1b2/up/../../x", "a1b2/up/12",
            "a1b2/doc/1\n", "a1b2/doc/1234567890123456",
        )) {
            assertNull("for <$text>", ArchiveDocumentId.parse(text))
        }
    }

    @Test
    fun tellsFilesFoldersAndUploadsApart() {
        val upload = ArchiveDocumentId.upload("a1", item)
        assertEquals(item, upload.uploadItem)
        assertFalse(upload.isDocument)
        assertTrue(ArchiveDocumentId.parse("a1/doc/3")!!.isDocument)
        for (entry in listOf("root", "all", "library/3")) {
            assertTrue(entry, ArchiveDocumentId("a1", entry).takesFiles)
        }
        for (entry in listOf("tag/3", "libraries", "doc/3", "correspondent/1", "view/1")) {
            assertFalse(entry, ArchiveDocumentId("a1", entry).takesFiles)
        }
    }

    @Test
    fun foldersOfDocumentsKeepTheirOrder() {
        for (entry in listOf("root", "all", "library/3", "tag/7/2", "view/1")) {
            assertTrue(entry, ArchiveDocumentId("a1", entry).keepsOrder)
        }
        for (entry in listOf("tags", "libraries", "doc/3", "up/$item")) {
            assertFalse(entry, ArchiveDocumentId("a1", entry).keepsOrder)
        }
    }

    @Test
    fun savedFilesGetAPlainNameWithTheExtensionOfTheirType() {
        fun pdf(name: String?) = savedFileName(name, "pdf") { it == "pdf" }
        assertEquals("Letter.pdf", pdf("Letter.pdf"))
        assertEquals("Letter.PDF", pdf("Letter.PDF"))
        assertEquals("Letter.pdf", pdf("Letter"))
        assertEquals("Letter.pdf", pdf("Letter."))
        assertEquals("Report v1.2.pdf", pdf("Report v1.2"))
        assertEquals("1 2 Letter.pdf", pdf("1/2 Letter"))
        assertEquals("a.jpeg", savedFileName("a.jpeg", "jpg") { it == "jpeg" })
        assertEquals("Letter", savedFileName("Letter", null) { false })
        assertNull(pdf(".."))
        assertNull(pdf(null))
    }
}
