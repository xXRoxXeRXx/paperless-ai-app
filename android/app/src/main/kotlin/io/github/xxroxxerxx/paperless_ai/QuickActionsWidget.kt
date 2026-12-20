package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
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
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextStyle

/** Puts [QuickActionsWidget] on the home screen. */
class QuickActionsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget = QuickActionsWidget()
}

/**
 * The Widget: buttons that open the app at a workflow, behind the app
 * lock, like the Shortcuts. It shows nothing from the Instance and never
 * talks to it (ADR 0003). 2×1 shows Scan paper and Search Documents, 4×1
 * all buttons the app wrote (HomeWidgetStore); with none, "Open app".
 * Material 3 colours, from the wallpaper on Android 12+.
 */
class QuickActionsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(NARROW, WIDE))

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

        /** 4 cells wide, 1 high. */
        val WIDE = DpSize(250.dp, 40.dp)

        /** The actions the narrow Widget keeps, when the Account has them. */
        private val NARROW_ACTIONS = setOf("scanPaper", "searchDocuments")

        fun buttonsFor(content: HomeWidgetContent, wide: Boolean): List<HomeWidgetButton> = when {
            content.actions.isEmpty() -> listOf(content.openApp)
            wide -> content.actions
            else -> content.actions.filter { it.id in NARROW_ACTIONS }.ifEmpty { content.actions.take(2) }
        }
    }
}

@Composable
private fun Buttons(content: HomeWidgetContent) {
    val wide = LocalSize.current.width >= QuickActionsWidget.WIDE.width
    val buttons = QuickActionsWidget.buttonsFor(content, wide)
    Row(
        modifier = GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .background(GlanceTheme.colors.widgetBackground)
            .cornerRadius(24.dp)
            .padding(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        buttons.forEachIndexed { index, button ->
            if (index > 0) Spacer(GlanceModifier.width(6.dp))
            ActionButton(button, GlanceModifier.defaultWeight().fillMaxHeight())
        }
    }
}

@Composable
private fun ActionButton(button: HomeWidgetButton, modifier: GlanceModifier) {
    val context = LocalContext.current
    val colors = GlanceTheme.colors
    Column(
        modifier = modifier
            .background(colors.primaryContainer)
            .cornerRadius(18.dp)
            .clickable(actionStartActivity(HomeWidgetLaunch.intent(context, button.link)))
            .padding(horizontal = 4.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Image(
            provider = ImageProvider(iconFor(button.id)),
            // The label below says what the button does.
            contentDescription = null,
            colorFilter = ColorFilter.tint(colors.onPrimaryContainer),
            modifier = GlanceModifier.size(22.dp),
        )
        Text(
            text = button.title,
            maxLines = 1,
            style = TextStyle(
                color = colors.onPrimaryContainer,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
            ),
        )
    }
}

private fun iconFor(id: String?): Int = when (id) {
    "scanPaper" -> R.drawable.widget_scan_paper
    "uploadFile" -> R.drawable.widget_upload_file
    "searchDocuments" -> R.drawable.widget_search_documents
    "archiveChat" -> R.drawable.widget_archive_chat
    else -> R.drawable.widget_open_app
}
