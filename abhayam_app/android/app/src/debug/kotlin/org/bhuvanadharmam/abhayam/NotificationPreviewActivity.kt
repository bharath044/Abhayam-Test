package org.bhuvanadharmam.abhayam

import android.app.Activity
import android.app.NotificationManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.os.Bundle
import android.util.Log

/** Local screenshot fixture, excluded from release builds. No FCM or server calls. */
class NotificationPreviewActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Verify the artwork itself has an opaque white backing, independently
        // of the adaptive icon's separate background. Run in light and dark mode.
        val drawable = requireNotNull(getDrawable(R.drawable.abhayam_brand_bitmap))
        val rendered = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, 96, 96)
        drawable.draw(Canvas(rendered))
        for ((x, y) in listOf(0 to 0, 95 to 0, 0 to 95, 95 to 95)) {
            check(rendered.getPixel(x, y) == Color.WHITE) { "Logo backing must be opaque white" }
        }
        rendered.recycle()
        Log.i("AbhayamLogoPreview", "Opaque white logo backing verified; uiMode=${resources.configuration.uiMode}")
        getSystemService(NotificationManager::class.java).cancel("abhayam:local-design-preview", 0)
        CareNotifications.showForeground(this, "local-design-preview",
            "ABHAYAM Care Request Update",
            "Your service request has been registered successfully.")
        finish()
    }
}
