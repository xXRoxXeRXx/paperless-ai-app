package io.github.xxroxxerxx.paperless_ai

import android.app.KeyguardManager
import android.content.Context
import android.os.SystemClock
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * What [ArchiveDocumentsProvider] knows without starting Flutter: the
 * locations, the app lock and its texts, as the app last published them
 * (`ProviderState` in lib/features/documents_provider/data/
 * provider_roots.dart). Holds no secret.
 */
internal class ArchiveProviderState private constructor(private val json: JSONObject) {
    class Root(val account: String, val summary: String, val canCreate: Boolean)

    val roots: List<Root>
        get() {
            val list = json.optJSONArray("roots") ?: JSONArray()
            return (0 until list.length()).mapNotNull { i ->
                val root = list.optJSONObject(i) ?: return@mapNotNull null
                // Unknown counts as allowed: the Instance decides in the end.
                Root(
                    root.getString("account"),
                    root.optString("summary"),
                    root.isNull("canCreate") || root.getBoolean("canCreate"),
                )
            }
        }

    /** How long an unlock lasts without use; null while the app lock is off. */
    val lockTimeoutMillis: Long?
        get() = if (json.isNull("lockTimeoutSeconds")) {
            null
        } else {
            json.getLong("lockTimeoutSeconds") * 1000
        }

    val mimeTypes: List<String>
        get() {
            val list = json.optJSONArray("mimeTypes") ?: JSONArray()
            return (0 until list.length()).map { list.getString(it) }
        }

    val unlockText: String get() = json.optString("unlockText")

    fun hasAccount(account: String) = roots.any { it.account == account }

    companion object {
        private const val PREFERENCES = "documents_provider"
        private const val KEY = "state"
        private const val CHANNEL = "paperless_ai/documents_provider_roots"

        fun read(context: Context): ArchiveProviderState {
            val text = preferences(context).getString(KEY, null)
            val json = try {
                JSONObject(text ?: "{}")
            } catch (_: org.json.JSONException) {
                JSONObject()
            }
            return ArchiveProviderState(json)
        }

        /** Registers the channel the app publishes its state on. */
        fun register(messenger: BinaryMessenger, context: Context) {
            val app = context.applicationContext
            MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
                when (call.method) {
                    "publish" -> {
                        publish(app, JSONObject(call.arguments as Map<*, *>))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        private fun publish(context: Context, json: JSONObject) {
            val before = read(context)
            val known = before.roots.associateBy { it.account }
            val roots = json.getJSONArray("roots")
            for (i in 0 until roots.length()) {
                val root = roots.getJSONObject(i)
                // Only the active Account's rights are known to the app.
                if (root.isNull("canCreate")) {
                    known[root.getString("account")]?.let { root.put("canCreate", it.canCreate) }
                }
            }
            if (json.toString() == before.json.toString()) return
            preferences(context).edit().putString(KEY, json.toString()).commit()
            // Turned on just now: what was browsed before asks again.
            if (before.lockTimeoutMillis == null) ArchiveLock.lock()
            ArchiveListings.clear()
            val accounts = read(context).roots.map { it.account }.toSet()
            ArchiveListings.executor.execute { ArchiveWrites.keepOnly(context, accounts) }
            context.contentResolver.notifyChange(
                DocumentsContract.buildRootsUri(ArchiveDocumentsProvider.authority(context)),
                null,
            )
        }

        private fun preferences(context: Context) =
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    }
}

/**
 * The app lock in the file picker. It opens with [ArchiveUnlockActivity]
 * and closes again once the archive was not browsed for the app lock's
 * time. "At once" is a minute here: every folder would ask otherwise.
 */
internal object ArchiveLock {
    private const val SHORTEST = 60_000L

    @Volatile
    private var usedAt: Long? = null

    fun unlocked() {
        usedAt = SystemClock.elapsedRealtime()
    }

    fun lock() {
        usedAt = null
    }

    /** Whether the archive may be browsed now; keeps an open lock open. */
    fun tryUse(context: Context, state: ArchiveProviderState): Boolean {
        val timeout = state.lockTimeoutMillis ?: return true
        // Without a screen lock nobody could unlock it; the app opens then too.
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        if (!keyguard.isDeviceSecure) return true
        val now = SystemClock.elapsedRealtime()
        val last = usedAt ?: return false
        if (now - last > maxOf(timeout, SHORTEST)) {
            usedAt = null
            return false
        }
        usedAt = now
        return true
    }
}
