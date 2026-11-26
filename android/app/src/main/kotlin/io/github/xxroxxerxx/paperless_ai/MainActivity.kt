package io.github.xxroxxerxx.paperless_ai

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerCameraChannel(flutterEngine)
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
