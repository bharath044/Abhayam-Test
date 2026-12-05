# Android icon

The application manifest must use `@mipmap/ic_abhayam_padded` for both
`android:icon` and `android:roundIcon`.

`notification_logo.png` is the supplied artwork. Copy it without modification to
`android/app/src/main/res/drawable-nodpi/abhayam_brand_artwork.png` when replacing it.
Native drawable XML puts it on an opaque white background with padding:

`abhayam_brand_bitmap.xml` composites a white plate directly behind the source
PNG, inside the adaptive foreground. Do not replace it with a bare bitmap:
the supplied PNG may have transparent pixels. An outer adaptive background
alone does not cover those pixels when a device renders only the foreground.

- Android 8+: adaptive icon with 28% foreground insets on each edge.
- Earlier supported Android versions: white square with 17% insets.

Android icon generation is disabled in both launcher-icon configurations because
the generator rewrites the manifest reference and bypasses these native resources.
The iOS generator configuration remains independent.

Notification content deliberately has no second logo or large icon. The system
controls the app identity header, app name, and icon mask; its appearance can vary
by device. Do not hide the app label to try to remove only the notification header.

After building, inspect the packaged manifest to confirm both icon attributes
reference the padded resource. Verify appearance on a device using a new
notification after updating the installed APK.
