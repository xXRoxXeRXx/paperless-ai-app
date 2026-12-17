package io.github.xxroxxerxx.paperless_ai

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.CalendarContract
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore

/**
 * A FragmentActivity, so local_auth can show the biometric prompt for the
 * app lock.
 */
class MainActivity : FlutterFragmentActivity() {
    private var folderAccess: FolderAccessChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        folderAccess = FolderAccessChannel(applicationContext, this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
        registerCameraChannel(flutterEngine)
        registerAppLockChannel(flutterEngine)
        registerCalendarChannel(flutterEngine)
        registerTrustStoreChannel(flutterEngine)
    }

    /** Hands the folder picker's answer to the Watched Folders channel. */
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (folderAccess?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    /**
     * Keeps the app's content out of the recents screen while the app lock
     * is on: uses `setRecentsScreenshotEnabled` on Android 13+ and
     * `FLAG_SECURE` on Android 8-12. Paired with `DeviceAppSwitcherPrivacy`
     * in lib/core/lock/app_switcher_privacy.dart.
     */
    private fun registerAppLockChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperless_ai/app_lock")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hidePreview" -> {
                        val hidden = call.arguments as? Boolean ?: false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            setRecentsScreenshotEnabled(!hidden)
                        } else if (hidden) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Opens the app's page in the system settings. The scanner in Google
     * Play services holds the camera permission itself, so Android needs
     * no status or request here. Paired with `DeviceCameraPermission` in
     * lib/core/scan/camera_permission.dart.
     */
    private fun registerCameraChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperless_ai/camera")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Opens the device's calendar app on a pre-filled new-event screen via
     * `Intent.ACTION_INSERT` and `CalendarContract.Events.CONTENT_URI`, which
     * requires no calendar permission. Paired with `DeviceCalendarChannel` in
     * lib/core/calendar/device_calendar.dart.
     */
    private fun registerCalendarChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperless_ai/calendar")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "addEvent" -> {
                        val title = call.argument<String>("title")
                        val description = call.argument<String>("description")
                        val beginTime = call.argument<Number>("beginTime")?.toLong()
                        val endTime = call.argument<Number>("endTime")?.toLong()
                        val allDay = call.argument<Boolean>("allDay") ?: false
                        if (title == null || beginTime == null || endTime == null) {
                            result.error("INVALID_ARGS", "Missing event fields", null)
                            return@setMethodCallHandler
                        }
                        val intent = Intent(Intent.ACTION_INSERT).apply {
                            data = CalendarContract.Events.CONTENT_URI
                            putExtra(CalendarContract.Events.TITLE, title)
                            if (description != null) {
                                putExtra(CalendarContract.Events.DESCRIPTION, description)
                            }
                            putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, beginTime)
                            putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endTime)
                            putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, allDay)
                            if (allDay) {
                                putExtra(CalendarContract.Events.EVENT_TIMEZONE, "UTC")
                            }
                        }
                        try {
                            startActivity(intent)
                            result.success(true)
                        } catch (_: ActivityNotFoundException) {
                            result.error("NO_CALENDAR_APP", "No calendar app available", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Hands Dart the CA certificates the user installed on the device
     * (Settings > Security > Encryption & credentials), DER-encoded. Dart's
     * TLS trusts only the system CAs on Android, so an Instance behind an
     * internal CA fails without them. Paired with `DeviceTrustStore` in
     * lib/core/instance/device_trust_store.dart.
     */
    private fun registerTrustStoreChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "paperless_ai/trust_store")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "userCertificates" -> {
                        try {
                            val store = KeyStore.getInstance("AndroidCAStore")
                            store.load(null)
                            val certificates = store.aliases().toList()
                                .filter { it.startsWith("user:") }
                                .mapNotNull { store.getCertificate(it)?.encoded }
                            result.success(certificates)
                        } catch (e: Exception) {
                            result.error("TRUST_STORE", e.javaClass.simpleName, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
