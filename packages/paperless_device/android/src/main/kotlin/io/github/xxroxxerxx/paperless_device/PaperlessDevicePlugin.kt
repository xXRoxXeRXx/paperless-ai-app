package io.github.xxroxxerxx.paperless_device

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding

/**
 * Registers the app's own device channels in every Flutter engine: the
 * app's, and the background engine WorkManager starts for Watched Folders,
 * which knows only plugins. Picking a folder needs the activity, so it
 * works in the app's engine only.
 */
class PaperlessDevicePlugin : FlutterPlugin, ActivityAware {
    private var folderAccess: FolderAccessChannel? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        val messenger = binding.binaryMessenger
        folderAccess = FolderAccessChannel(context).also { it.register(messenger) }
        DeviceStateChannel(context).register(messenger)
        TrustStoreChannel.register(messenger)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        folderAccess = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        folderAccess?.let {
            it.activity = binding.activity
            binding.addActivityResultListener(it)
        }
    }

    override fun onDetachedFromActivity() {
        folderAccess?.let {
            it.activity = null
            activityBinding?.removeActivityResultListener(it)
        }
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
