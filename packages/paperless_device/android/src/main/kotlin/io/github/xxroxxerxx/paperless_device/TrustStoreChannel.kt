package io.github.xxroxxerxx.paperless_device

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore

/**
 * Hands Dart the CA certificates the user installed on the device
 * (Settings > Security > Encryption & credentials), DER-encoded. Dart's
 * TLS trusts only the system CAs on Android, so an Instance behind an
 * internal CA fails without them. Paired with `DeviceTrustStore` in the
 * app's lib/core/instance/device_trust_store.dart.
 */
object TrustStoreChannel {
    const val CHANNEL = "paperless_ai/trust_store"

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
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
