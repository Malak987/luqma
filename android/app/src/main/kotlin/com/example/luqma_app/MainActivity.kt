package com.example.luqma_app

import android.app.NotificationManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        logLaunchIntent("onCreate", intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        logLaunchIntent("onNewIntent", intent)
        // FlutterFire and flutter_local_notifications own intent delivery.
        super.onNewIntent(intent)
    }

    private fun logLaunchIntent(event: String, launchIntent: Intent?) {
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) == 0) return
        val action = when (launchIntent?.action) {
            Intent.ACTION_MAIN -> "MAIN"
            Intent.ACTION_VIEW -> "VIEW"
            "FLUTTER_NOTIFICATION_CLICK" -> "FLUTTER_NOTIFICATION_CLICK"
            "SELECT_NOTIFICATION" -> "SELECT_NOTIFICATION"
            null -> "none"
            else -> "other"
        }
        val hasMessageId = runCatching {
            launchIntent?.hasExtra("google.message_id") == true ||
                launchIntent?.hasExtra("message_id") == true
        }.getOrDefault(false)
        val fromHistory =
            ((launchIntent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        val delegate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            runCatching { getSystemService(NotificationManager::class.java)?.notificationDelegate }
                .fold(
                    onSuccess = { when (it) {
                        null -> "none"
                        "com.google.android.gms" -> "play_services"
                        else -> "other"
                    } },
                    onFailure = { "unavailable" },
                )
        } else {
            "unsupported"
        }
        // Actions and extras can come from other apps. Emit only fixed labels
        // and presence flags; never dump an Intent, Bundle, or their values.
        Log.d("LuqmaFcmIntent", "[LUQMA_FCM_NATIVE] $event action=$action " +
            "hasFcmMessageId=$hasMessageId fromHistory=$fromHistory delegate=$delegate")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "luqma/share")
            .setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                if (call.method != "share" || text == null) {
                    result.notImplemented()
                } else {
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    startActivity(Intent.createChooser(intent, null))
                    result.success(null)
                }
            }
    }
}
