package org.bhuvanadharmam.abhayam

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Bundle

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        CareNotifications.ensureChannel(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "abhayam/notifications")
            .setMethodCallHandler { call, result ->
                if (call.method != "showForeground") {
                    result.notImplemented()
                } else {
                    val id = call.argument<String>("messageId")
                    if (id.isNullOrBlank()) {
                        result.error("missing_id", "FCM message ID is required", null)
                    } else {
                        try {
                            result.success(CareNotifications.showForeground(this, id,
                                call.argument<String>("title") ?: "Abhayam",
                                call.argument<String>("body") ?: ""))
                        } catch (_: RuntimeException) {
                            result.error("notification_failed", "Unable to display notification", null)
                        }
                    }
                }
            }
    }
}
