package io.github.xxroxxerxx.paperless_ai

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.util.Log
import androidx.glance.appwidget.updateAll
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

/** One button of the Widget: its action id (null for "Open app"), label and link. */
data class HomeWidgetButton(val id: String?, val title: String, val link: String)

/**
 * What the Widget shows, as the app last wrote it: the action buttons, or
 * only [openApp] when there are none. Holds nothing from the Instance.
 */
data class HomeWidgetContent(val actions: List<HomeWidgetButton>, val openApp: HomeWidgetButton)

/**
 * The Widget's content in the app's own SharedPreferences. Written by the
 * app (`DeviceHomeWidget` in lib/core/home_widget/home_widget.dart), read
 * by [QuickActionsWidget].
 */
object HomeWidgetStore {
    private const val PREFERENCES = "home_widget"
    private const val KEY = "content"

    /** The link that only opens the app, as `homeWidgetLink(null)` builds it. */
    private const val OPEN_APP_LINK = "io.github.xxroxxerxx.paperlessai.widget://open"

    private fun preferences(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    fun write(context: Context, json: String) {
        preferences(context).edit().putString(KEY, json).apply()
    }

    /** The stored content; only "Open app" before the app first wrote it. */
    fun read(context: Context): HomeWidgetContent {
        val fallback = HomeWidgetButton(null, context.getString(R.string.widget_open_app), OPEN_APP_LINK)
        val json = preferences(context).getString(KEY, null)
            ?: return HomeWidgetContent(emptyList(), fallback)
        return try {
            val root = JSONObject(json)
            val actions = root.getJSONArray("actions")
            val openApp = root.getJSONObject("openApp")
            HomeWidgetContent(
                actions = List(actions.length()) { i ->
                    val action = actions.getJSONObject(i)
                    HomeWidgetButton(action.getString("id"), action.getString("title"), action.getString("link"))
                },
                openApp = HomeWidgetButton(null, openApp.getString("title"), openApp.getString("link")),
            )
        } catch (_: org.json.JSONException) {
            HomeWidgetContent(emptyList(), fallback)
        }
    }

    /** The content each time the app writes it anew. */
    fun updates(context: Context): Flow<HomeWidgetContent> = callbackFlow {
        val preferences = preferences(context)
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == KEY) trySend(read(context))
        }
        preferences.registerOnSharedPreferenceChangeListener(listener)
        awaitClose { preferences.unregisterOnSharedPreferenceChangeListener(listener) }
    }
}

/**
 * The `paperless_ai/home_widget` channel of one engine: takes the Widget's
 * content from Dart and hands Dart the link of each Widget button tapped.
 * Paired with `DeviceHomeWidget` in lib/core/home_widget/home_widget.dart.
 *
 * A button opens MainActivity with [ACTION] and its link in [EXTRA_LINK]
 * (no intent data: the single sign-on scheme is not reused, ADR 0006). The
 * link is held until Dart asks for it, so the button that started the app
 * is not lost; Dart reads it strictly and only opens a screen.
 */
class HomeWidgetLaunch {
    private var channel: MethodChannel? = null
    private var pending: String? = null

    /** True once Dart took the held link: later links go to it at once. */
    private var listening = false

    fun register(messenger: BinaryMessenger, context: Context) {
        val appContext = context.applicationContext
        channel = MethodChannel(messenger, "paperless_ai/home_widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "setContent" -> {
                        val json = call.arguments as? String
                        if (json == null) {
                            result.error("INVALID_ARGS", "Missing content", null)
                            return@setMethodCallHandler
                        }
                        HomeWidgetStore.write(appContext, json)
                        // Starts the Widgets that are not running; the
                        // running ones follow HomeWidgetStore.updates.
                        scope.launch { QuickActionsWidget().updateAll(appContext) }
                        result.success(null)
                    }
                    "takeLaunch" -> {
                        listening = true
                        result.success(pending)
                        pending = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /**
     * Keeps the link of [intent] when a Widget button sent it. [fresh] is
     * false for an intent restored with the activity, already handled; one
     * reopened from the recents screen is skipped as well.
     */
    fun take(intent: Intent?, fresh: Boolean) {
        if (!fresh || intent?.action != ACTION) return
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val link = intent.getStringExtra(EXTRA_LINK) ?: return
        val channel = channel
        if (listening && channel != null) {
            channel.invokeMethod("launch", link)
        } else {
            pending = link
        }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        listening = false
    }

    companion object {
        const val ACTION = "io.github.xxroxxerxx.paperless_ai.action.WIDGET"
        const val EXTRA_LINK = "io.github.xxroxxerxx.paperless_ai.extra.WIDGET_LINK"

        private const val TAG = "HomeWidgetLaunch"

        /**
         * Reaches the running MainActivity with onNewIntent, also while the
         * file picker or the scanner it started covers it (singleTop alone
         * would stack a second MainActivity, with its own engine, on top):
         * those are closed as cancelled.
         */
        const val LAUNCH_FLAGS = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP

        // A Widget the system cannot redraw now must not take the app down:
        // it is drawn from HomeWidgetStore the next time anyway.
        private val scope = CoroutineScope(
            SupervisorJob() + Dispatchers.Default +
                CoroutineExceptionHandler { _, error -> Log.w(TAG, "Could not update the Widget", error) },
        )

        /** The explicit intent a Widget button opens MainActivity with. */
        fun intent(context: Context, link: String): Intent =
            Intent(context, MainActivity::class.java)
                .setAction(ACTION)
                .putExtra(EXTRA_LINK, link)
                .addFlags(LAUNCH_FLAGS)
    }
}
