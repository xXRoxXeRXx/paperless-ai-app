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
    fun sizeDecidesTheSlots() {
        assertEquals(1, QuickActionsWidget.slotsFor(QuickActionsWidget.NARROW.width))
        assertEquals(2, QuickActionsWidget.slotsFor(QuickActionsWidget.MEDIUM.width))
        assertEquals(Int.MAX_VALUE, QuickActionsWidget.slotsFor(QuickActionsWidget.WIDE.width))
    }

    @Test
    fun wideShowsEveryAction() {
        assertEquals(
            listOf("scanPaper", "uploadFile", "searchDocuments", "archiveChat"),
            ids(QuickActionsWidget.actionsFor(all, Int.MAX_VALUE)),
        )
    }

    @Test
    fun mediumShowsScanAndSearch() {
        assertEquals(listOf("scanPaper", "searchDocuments"), ids(QuickActionsWidget.actionsFor(all, 2)))
    }

    @Test
    fun narrowShowsScan() {
        assertEquals(listOf("scanPaper"), ids(QuickActionsWidget.actionsFor(all, 1)))
    }

    @Test
    fun withoutUploadSearchComesFirst() {
        val readOnly = HomeWidgetContent(listOf(button("searchDocuments"), button("archiveChat")), openApp)
        assertEquals(listOf("searchDocuments"), ids(QuickActionsWidget.actionsFor(readOnly, 1)))
        assertEquals(listOf("searchDocuments", "archiveChat"), ids(QuickActionsWidget.actionsFor(readOnly, 2)))
    }

    @Test
    fun signedOutHasNoActions() {
        val signedOut = HomeWidgetContent(emptyList(), openApp)
        assertEquals(emptyList<HomeWidgetButton>(), QuickActionsWidget.actionsFor(signedOut, Int.MAX_VALUE))
    }

    @Test
    fun buttonReachesTheRunningActivity() {
        val flags = HomeWidgetLaunch.LAUNCH_FLAGS
        assertTrue(flags and Intent.FLAG_ACTIVITY_CLEAR_TOP != 0)
        assertTrue(flags and Intent.FLAG_ACTIVITY_SINGLE_TOP != 0)
    }
}
