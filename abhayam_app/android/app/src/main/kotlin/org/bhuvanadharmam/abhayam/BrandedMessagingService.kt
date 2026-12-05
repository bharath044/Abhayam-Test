package org.bhuvanadharmam.abhayam

import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.util.Log
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/** Applies the same single-header content to Firebase background notifications. */
class BrandedMessagingService : FlutterFirebaseMessagingService() {
    override fun handleIntent(intent: Intent) {
        val isNotification = intent.action == "com.google.android.c2dm.intent.RECEIVE" &&
            (intent.getStringExtra("gcm.n.e") == "1" ||
                intent.getStringExtra("gcm.notification.e") == "1")
        var notificationTag: String? = null
        if (isNotification && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            notificationTag = intent.getStringExtra("gcm.n.tag")
                ?: intent.getStringExtra("gcm.notification.tag")
                ?: "abhayam:${intent.getStringExtra("google.message_id") ?: java.util.UUID.randomUUID()}"
            intent.putExtra("gcm.n.tag", notificationTag)
            // Keep the required status icon separate from the system's app-identity logo.
            intent.putExtra("gcm.n.icon", "ic_stat_abhayam")
        }
        // Preserve Firebase delivery, token callbacks, tap intents and foreground behaviour.
        super.handleIntent(intent)
        if (notificationTag == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        try {
            val manager = getSystemService(NotificationManager::class.java)
            val posted = manager.activeNotifications.firstOrNull { it.tag == notificationTag }
                ?: return // Never recreate foreground, blocked or dismissed notifications.
            val title = posted.notification.extras.getCharSequence(Notification.EXTRA_TITLE) ?: "Abhayam"
            val body = posted.notification.extras.getCharSequence(Notification.EXTRA_TEXT) ?: ""
            val branded = CareNotifications.decorate(this,
                Notification.Builder.recoverBuilder(this, posted.notification), title, body)
                .setOnlyAlertOnce(true)
                .build()
            // Replace the same card silently, retaining its original PendingIntent and channel.
            manager.notify(posted.tag, posted.id, branded)
        } catch (error: RuntimeException) {
            // A cosmetic failure must not prevent the original care notification from arriving.
            Log.w("AbhayamNotification", "Unable to decorate notification logo", error)
        }
    }

}
