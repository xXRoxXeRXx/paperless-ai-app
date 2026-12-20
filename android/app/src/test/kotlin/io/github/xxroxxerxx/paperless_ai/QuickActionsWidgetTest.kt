package io.github.xxroxxerxx.paperless_ai

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class QuickActionsWidgetTest {
    private fun button(id: String) = HomeWidgetButton(id, id, "io.github.xxroxxerxx.paperlessai.widget://open/$id")

    private val openApp = HomeWidgetButton(null, "Open app", "io.github.xxroxxerxx.paperlessai.widget://open")

    private val all = HomeWidgetContent(
        listOf(button("scanPaper"), button("uploadFile"), button("searchDocuments"), button("archiveChat")),
        openApp,
    )

    private fun ids(buttons: List<HomeWidgetButton>) = buttons.map { it.id }

    @Test
    fun wideShowsEveryButton() {
        assertEquals(
            listOf("scanPaper", "uploadFile", "searchDocuments", "archiveChat"),
            ids(QuickActionsWidget.buttonsFor(all, wide = true)),
        )
    }

    @Test
    fun narrowShowsScanAndSearch() {
        assertEquals(
            listOf("scanPaper", "searchDocuments"),
            ids(QuickActionsWidget.buttonsFor(all, wide = false)),
        )
    }

    @Test
    fun narrowWithoutUploadShowsSearchOnly() {
        val readOnly = HomeWidgetContent(listOf(button("searchDocuments"), button("archiveChat")), openApp)
        assertEquals(listOf("searchDocuments"), ids(QuickActionsWidget.buttonsFor(readOnly, wide = false)))
    }

    @Test
    fun withoutActionsOnlyOpenApp() {
        val signedOut = HomeWidgetContent(emptyList(), openApp)
        assertEquals(listOf(openApp), QuickActionsWidget.buttonsFor(signedOut, wide = true))
        assertEquals(listOf(openApp), QuickActionsWidget.buttonsFor(signedOut, wide = false))
    }

    @Test
    fun buttonReachesTheRunningActivity() {
        val flags = HomeWidgetLaunch.LAUNCH_FLAGS
        assertTrue(flags and Intent.FLAG_ACTIVITY_CLEAR_TOP != 0)
        assertTrue(flags and Intent.FLAG_ACTIVITY_SINGLE_TOP != 0)
    }
}
