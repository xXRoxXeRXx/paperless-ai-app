package io.github.xxroxxerxx.paperless_ai

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.os.Bundle

/**
 * Asks the owner to confirm with the device's screen lock before the file
 * picker shows the archive, while the app lock is on. The picker opens it
 * from the exception [ArchiveDocumentsProvider] throws and loads the folder
 * again when it ends with RESULT_OK. Shows nothing of its own and needs no
 * Flutter.
 */
class ArchiveUnlockActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return
        val text = ArchiveProviderState.read(this).unlockText
        // Offers biometrics and the device PIN, as the app's own prompt.
        @Suppress("DEPRECATION")
        val intent = getSystemService(KeyguardManager::class.java)
            .createConfirmDeviceCredentialIntent(text, null)
        if (intent == null) {
            // No screen lock (any more): there is nothing to confirm.
            done()
        } else {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        if (resultCode == RESULT_OK) done() else finish()
    }

    private fun done() {
        ArchiveLock.unlocked()
        setResult(RESULT_OK)
        finish()
    }

    private companion object {
        const val REQUEST = 1
    }
}
