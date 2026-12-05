package org.bhuvanadharmam.abhayam

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.widget.RemoteViews

/** Shared foreground/background notification presentation. */
object CareNotifications {
    const val CHANNEL_ID = "abhayam_updates"

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "Care request updates", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "ABHAYAM assignments and care request updates"
            channel.lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    fun showForeground(context: Context, messageId: String, title: String, body: String): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
        ensureChannel(context)
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        val tag = "abhayam:$messageId"
        if (Build.VERSION.SDK_INT >= 24 && manager.activeNotifications.any { it.tag == tag }) return true

        val launch = Intent(context, MainActivity::class.java).apply {
            action = "abhayam.notification.$messageId"
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            // FlutterFire's receiver already stores this message for both warm and cold tap handling.
            putExtra("google.message_id", messageId)
        }
        val tap = PendingIntent.getActivity(context, messageId.hashCode(), launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL_ID) else Notification.Builder(context)
        builder.setSmallIcon(R.drawable.ic_stat_abhayam)
            .setContentTitle(title).setContentText(body)
            .setContentIntent(tap).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPriority(Notification.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_ALL)
            .setOnlyAlertOnce(true)
        manager.notify(tag, 0, decorate(context, builder, title, body).build())
        return true
    }

    fun decorate(context: Context, builder: Notification.Builder, title: CharSequence, body: CharSequence): Notification.Builder {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return builder
        // Android supplies the app-name header. Keep event information in one
        // normal-weight message instead of adding another bold heading.
        val event = title.toString().replace(
            Regex("^(\\s*[^\\p{L}\\p{N}]*)(?i:abhayam)\\b[\\s:–—-]*"), "$1"
        ).trim()
        val details = body.toString().trim()
        val message = when {
            event.isBlank() -> details
            details.isBlank() -> event
            details.startsWith(event, ignoreCase = true) -> details
            else -> "$event — $details"
        }
        val customCollapsed = content(context, message, false)
        val customExpanded = content(context, message, true)

        val brandIcon = try {
            android.graphics.BitmapFactory.decodeResource(context.resources, R.drawable.abhayam_notification_logo)
        } catch (e: Exception) {
            null
        }

        @Suppress("DEPRECATION")
        return builder.setSmallIcon(R.drawable.ic_stat_abhayam)
            .setLargeIcon(brandIcon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
    }

    private fun content(context: Context, message: CharSequence, expanded: Boolean): RemoteViews {
        return RemoteViews(context.packageName, R.layout.notification_care_update).apply {
            setTextViewText(R.id.notification_body, message)
            setInt(R.id.notification_body, "setMaxLines", if (expanded) 8 else 3)
        }
    }

}
