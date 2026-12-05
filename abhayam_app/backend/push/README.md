# Android push notifications

## Changes

- Flutter uses Firebase Core/Messaging with the existing `android/app/google-services.json` (project `abhayam-67fa1`, package `com.divasprik.abhayam`). Notification permission is requested after sign-in; registration is retried on resume/network failure and when Firebase rotates the token.
- Background and foreground notifications use the Android `abhayam_updates` high-importance channel and the same left-logo card. Flutter `onMessage` invokes the native foreground renderer through `abhayam/notifications`; repeated callbacks for the same FCM message ID display once. Silent data messages remain silent. Tapping uses the original FCM message ID to open Notifications & Alerts after login and dashboard initialization.
- PHP sends through FCM HTTP v1 with OAuth/RS256, verified TLS, and a cached short-lived access token. `accepted` means FCM accepted the request, not confirmed device delivery.
- Push runs independently before the ANT CRM send. Lock-screen alerts contain a generic update; users view private case details inside the app.
- Each authenticated user can have multiple devices. Logout unregisters the current token and revokes its push session. Invalid/expired Firebase tokens are removed after an `UNREGISTERED` response. Old registration records stop receiving messages after 30 days without app activity.
- Login/register now issue random opaque tokens stored as SHA-256 hashes in `push_sessions`. The new `/fcm/*` endpoints require one of these verified sessions, and ignore client-supplied recipient/user ids. Existing sessions must sign in again once. This adds authentication to push endpoints only; it does not retrofit authorization on the rest of the legacy API.

## Required server setup

1. Obtain the **service account** JSON for `abhayam-67fa1` from Firebase Project settings → Service accounts. `google-services.json` is client configuration and cannot authorize server sends.
2. Store it outside the publicly served directory, readable only by the PHP service account. Never add it to Git, APK assets, Flutter source, or `public_html`.
3. Set `FIREBASE_SERVICE_ACCOUNT_FILE=/absolute/private/path/firebase-service-account.json` (or `GOOGLE_APPLICATION_CREDENTIALS`) in the PHP-FPM environment. Restart/reload PHP-FPM as appropriate. Ensure the FCM HTTP v1 API is enabled and the service account can send FCM messages.
4. Deploy `api_v2.php` **together with the `push/` directory**. PHP needs cURL, OpenSSL, PDO/MySQL and a working CA trust store. The additive `push_sessions` and `push_devices` tables are created on first login/registration; grant CREATE or run the CREATE statements in `bootstrap.php` as a migration.
5. Install the rebuilt Android APK, sign out/in, and allow Android notification permission. Notifications & Alerts has a bell action to retry setup and show registration status.

Android uses `AppConfig.apiBaseUrl`, currently `https://app.abhayam.in/api_v2.php`. Deploy the backend bundle to the API host in the installed APK's configuration; older APKs may still use a different host. Both `/sos_cases` and the mobile client's `/rest/sos_cases` route invoke the same service-request notification handler.

The previously malformed `deploy_web_build` upload handler is disabled (HTTP 410). Use the authenticated server deployment mechanism. Other deployment/debug code was not redesigned as part of FCM.

## Verification

### Notification layout and duplicate suppression (September 2026)

Deploy `api_v2.php` and the complete `push/` directory, including `Dedup.php` and
`NotificationPolicy.php`, together. The new
`push_delivery_claims` table is created by `pushSchema` (CREATE permission required).
Case pushes originate in lifecycle handlers; `/whatsapp/send` no longer duplicates
them for typed client WhatsApp requests. Legacy client timeline callbacks retain
progress pushes but do not repeat creation/assignment/completion/cancellation pushes.
Repeated assignment saves are ignored when the assigned executive has not changed.
Saving notes or re-saving the same status does not replay status, completion or
cancellation alerts. Notification titles follow the explicit event, not keywords
in a patient's complaint. The app no longer re-sends creation WhatsApp messages
from generic stakeholder updates; the creation API owns those messages.

Per-device atomic claims suppress duplicate event callbacks for 120 seconds, including
phone/id aliases and differing message titles. Distinct cases, statuses and executives
remain separate. Later repeats can send again after the window. A failed or uncertain
send is also reserved for the window to avoid blindly retrying an unknown outcome.
This is burst deduplication, not a persistent event outbox or an exactly-once guarantee.

The rebuilt Android app renders the supplied logo on opaque white in the left content
column and clears the right-hand large icon. Launcher/splash assets are unchanged.
Android retains its system notification header/small icon, whose position is controlled
by the OS/OEM. Custom content needs Android 7+; older devices retain the standard layout.
Verify collapsed, expanded and heads-up notifications in light/dark mode on the target
phone. Existing delivered cards are not retroactively rewritten by an APK update.

Run `php push/tests.php` (offline fake transport; no user receives messages), PHP lint, Dart analysis and an Android APK build.

Run `flutter test test/foreground_notification_test.dart` for foreground display, duplicate
callbacks, silent updates, permission/error handling and platform gating. These mocked
channel checks do not establish real-device delivery. On the updated APK verify:
1. Create a request while the app stays open: one system notification appears.
2. Minimize the app and create a request from another authorized session: one background notification appears.
3. Close the app normally and repeat: tap the notification to open Alerts after initialization.
Also check notification permission/channel settings; foreground display respects disabled notifications.

On an authorized test device after registration, `POST /fcm/test` with its bearer session sends a fixed notification only to the signed-in user's devices. No public GET test or arbitrary-recipient send endpoint is enabled. Test foreground, minimized, and normally closed app; Android force-stop suppresses delivery until the app is reopened. Check permission denial, sign-out, token refresh and a second device. Do not mass-send to users as a test.

Android 13+ requires the runtime notification permission. Battery/network restrictions and disabled notification channels can affect device display even after an accepted FCM response.

Web/iOS are intentionally not enabled by this Android-only change. They need their own Firebase app configuration and Web VAPID/APNs setup.
