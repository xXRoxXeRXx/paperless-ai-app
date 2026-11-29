package io.github.xxroxxerxx.paperless_ai

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * A FragmentActivity, so local_auth can show the biometric prompt for the
 * app lock.
 */
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerCameraChannel(flutterEngine)
        registerAppLockChannel(flutterEngine)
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
}
