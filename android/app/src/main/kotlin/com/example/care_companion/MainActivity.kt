package com.example.care_companion

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val DEEP_LINK_CHANNEL = "care_companion/deep_links"
    private val METHOD_INVITATION = "invitation_link"

    private var deepLinkChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        deepLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEEP_LINK_CHANNEL
        )

        // Handle the intent that launched the app initially
        intent?.let { handleIntent(it) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent) {
        val action = intent.action
        val data: Uri? = intent.data

        android.util.Log.d("MainActivity", "🔗 [Deep Link] Intent received: action=$action, data=$data")

        if (Intent.ACTION_VIEW == action && data != null) {
            android.util.Log.d("MainActivity", "🔗 [Deep Link] Invoking method channel with: ${data.toString()}")
            deepLinkChannel?.invokeMethod(METHOD_INVITATION, data.toString())
        } else {
            android.util.Log.d("MainActivity", "⚠️ [Deep Link] Intent ignored: action=$action, data=$data")
        }
    }
}
