package com.example.barcode_app_mywork

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // Keep release launches free of external Flutter arguments and deep links.
    // FlutterFire resolves notification taps against its own received-message store.
    private fun launcherIntent(incoming: Intent): Intent {
        val debugging = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (debugging) return incoming
        return Intent(Intent.ACTION_MAIN).setClass(this, MainActivity::class.java).apply {
            for (name in listOf("google.message_id", "message_id")) {
                val value = incoming.getStringExtra(name)
                if (!value.isNullOrEmpty() && value.length <= 256) putExtra(name, value)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        setIntent(launcherIntent(intent))
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(launcherIntent(intent))
    }

    override fun onPause() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
