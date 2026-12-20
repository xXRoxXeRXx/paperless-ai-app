package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

/** Puts [QuickActionsWidget] on the home screen. */
class QuickActionsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = QuickActionsWidget()
}

/**
 * The Widget: buttons that open the app at a workflow, behind the app
 * lock, like the Shortcuts. It shows nothing from the Instance and never
 * talks to it (ADR 0003). The first button, light and round, carries the
 * app's mark and opens the app; the actions the app wrote
 * (HomeWidgetStore) follow as icon-only tiles: Scan paper at 2×1 (then one
 * pill), Scan paper and Search Documents at 3×1, all
 * at 4×1. Material 3 colours, from the wallpaper on Android 12+.
 */
class QuickActionsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(NARROW, MEDIUM, WIDE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val initial = HomeWidgetStore.read(context)
        provideContent {
            val updates = remember { HomeWidgetStore.updates(context) }
            val content by updates.collectAsState(initial)
            GlanceTheme { Buttons(content) }
        }
    }

    companion object {
        /** 2 cells wide, 1 high. */
        val NARROW = DpSize(110.dp, 40.dp)

        /** 3 cells wide, 1 high. */
        val MEDIUM = DpSize(180.dp, 40.dp)

        /** 4 cells wide, 1 high. */
        val WIDE = DpSize(250.dp, 40.dp)

        /** The actions kept first when not all fit, when the Account has them. */
        private val PRIORITY = listOf("scanPaper", "searchDocuments", "uploadFile", "archiveChat")

        /** How many actions fit next to the app button at [width]. */
        fun slotsFor(width: Dp): Int = when {
            width >= WIDE.width -> Int.MAX_VALUE
            width >= MEDIUM.width -> 2
            else -> 1
        }

        /**
         * The actions shown next to the app button: at most [slots], Scan
         * paper and Search Documents first, in the order the app wrote them.
         */
        fun actionsFor(content: HomeWidgetContent, slots: Int): List<HomeWidgetButton> {
            if (content.actions.size <= slots) return content.actions
            val kept = content.actions
                .sortedBy { PRIORITY.indexOf(it.id).let { i -> if (i < 0) PRIORITY.size else i } }
                .take(slots)
                .toSet()
            return content.actions.filter { it in kept }
        }
    }
}

@Composable
private fun Buttons(content: HomeWidgetContent) {
    val slots = QuickActionsWidget.slotsFor(LocalSize.current.width)
    val actions = QuickActionsWidget.actionsFor(content, slots)
    when {
        // Signed out: only the app button, named "Open app" where it fits.
        actions.isEmpty() -> AppPill(content.openApp, label = content.openApp.title.takeIf { slots > 1 }, action = null)
        // Narrow: a pill with the app's mark and one round action; a name
        // would be cut to a letter there.
        slots == 1 -> AppPill(content.openApp, label = null, action = actions.first())
        else -> Row(
            modifier = GlanceModifier
                .fillMaxSize()
                .appWidgetBackground()
                .background(GlanceTheme.colors.widgetBackground)
                .cornerRadius(28.dp)
                .padding(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val tile = GlanceModifier.defaultWeight().fillMaxHeight()
            AppButton(content.openApp, tile)
            actions.forEach { action ->
                Spacer(GlanceModifier.width(6.dp))
                ActionTile(action, tile)
            }
        }
    }
}

/** The light, round button with the app's mark that opens the app. */
@Composable
private fun AppButton(openApp: HomeWidgetButton, modifier: GlanceModifier) {
    val colors = GlanceTheme.colors
    Box(
        modifier = modifier
            .background(colors.primary)
            .cornerRadius(999.dp)
            .clickable(launch(openApp)),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            provider = ImageProvider(R.drawable.widget_app_mark),
            contentDescription = openApp.title,
            colorFilter = ColorFilter.tint(colors.onPrimary),
            modifier = GlanceModifier.size(28.dp),
        )
    }
}

/** An icon-only action; its label is what screen readers say. */
@Composable
private fun ActionTile(button: HomeWidgetButton, modifier: GlanceModifier) {
    val colors = GlanceTheme.colors
    Box(
        modifier = modifier
            .background(colors.surfaceVariant)
            .cornerRadius(20.dp)
            .clickable(launch(button)),
        contentAlignment = Alignment.Center,
    ) {
        Image(
            provider = ImageProvider(iconFor(button.id)),
            contentDescription = button.title,
            colorFilter = ColorFilter.tint(colors.onSurfaceVariant),
            modifier = GlanceModifier.size(24.dp),
        )
    }
}

/**
 * The whole Widget as one light pill: the app's mark, with [label] when
 * given, opens the app; [action], when there is one, sits in a round
 * button at the end.
 */
@Composable
private fun AppPill(openApp: HomeWidgetButton, label: String?, action: HomeWidgetButton?) {
    val colors = GlanceTheme.colors
    Row(
        modifier = GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .background(colors.primary)
            .cornerRadius(999.dp)
            .padding(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = GlanceModifier
                .defaultWeight()
                .fillMaxHeight()
                .cornerRadius(999.dp)
                .clickable(launch(openApp))
                .padding(start = 12.dp, end = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = if (label == null) Alignment.CenterHorizontally else Alignment.Start,
        ) {
            Image(
                provider = ImageProvider(R.drawable.widget_app_mark),
                // With a label, the label names the button.
                contentDescription = if (label == null) openApp.title else null,
                colorFilter = ColorFilter.tint(colors.onPrimary),
                modifier = GlanceModifier.size(28.dp),
            )
            if (label != null) {
                Spacer(GlanceModifier.width(10.dp))
                Text(
                    text = label,
                    maxLines = 1,
                    style = TextStyle(color = colors.onPrimary, fontSize = 16.sp, fontWeight = FontWeight.Medium),
                )
            }
        }
        if (action != null) {
            Box(
                modifier = GlanceModifier
                    .size(48.dp)
                    .background(colors.onPrimary)
                    .cornerRadius(999.dp)
                    .clickable(launch(action)),
                contentAlignment = Alignment.Center,
            ) {
                Image(
                    provider = ImageProvider(iconFor(action.id)),
                    contentDescription = action.title,
                    colorFilter = ColorFilter.tint(colors.primary),
                    modifier = GlanceModifier.size(24.dp),
                )
            }
        }
    }
}

@Composable
private fun launch(button: HomeWidgetButton) =
    actionStartActivity(HomeWidgetLaunch.intent(LocalContext.current, button.link))

private fun iconFor(id: String?): Int = when (id) {
    "scanPaper" -> R.drawable.widget_scan_paper
    "uploadFile" -> R.drawable.widget_upload_file
    "searchDocuments" -> R.drawable.widget_search_documents
    "archiveChat" -> R.drawable.widget_archive_chat
    else -> R.drawable.widget_open_app
}
