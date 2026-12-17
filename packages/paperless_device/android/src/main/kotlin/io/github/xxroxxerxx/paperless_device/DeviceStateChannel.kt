package io.github.xxroxxerxx.paperless_device

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * What Watched Folders need to know about the device: whether the current
 * network is metered (mobile data, a hotspot), and whether battery
 * optimisation may hold back the app's background runs, with a link to its
 * system setting, and the device's name from its settings. Paired with `DeviceState` in the app's
 * lib/core/background/device_state.dart.
 */
class DeviceStateChannel(private val context: Context) {
    companion object {
        const val CHANNEL = "paperless_ai/device_state"
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isMeteredNetwork" -> {
                    val connectivity = context.getSystemService(ConnectivityManager::class.java)
                    // No network counts as metered: nothing should start then.
                    result.success(connectivity?.activeNetwork == null || connectivity.isActiveNetworkMetered)
                }
                "isBatteryOptimized" -> {
                    val power = context.getSystemService(PowerManager::class.java)
                    result.success(power?.isIgnoringBatteryOptimizations(context.packageName) != true)
                }
                "deviceName" -> {
                    // The name the user gave the device (Settings > About);
                    // null where the system keeps none.
                    val name = try {
                        Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
                    } catch (_: Exception) {
                        null
                    }
                    result.success(name?.trim()?.takeIf { it.isNotEmpty() })
                }
                "openBatteryOptimizationSettings" -> {
                    // The list of apps, which needs no special permission;
                    // the user picks the app there.
                    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        context.startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
