import 'package:flutter/services.dart';

void playAlertTonePlatform() {
  try {
    SystemSound.play(SystemSoundType.alert).catchError((_) {});
    HapticFeedback.heavyImpact().catchError((_) {});
  } catch (_) {}
}

void playUpdateTonePlatform() {
  try {
    SystemSound.play(SystemSoundType.click).catchError((_) {});
    HapticFeedback.mediumImpact().catchError((_) {});
  } catch (_) {}
}

void showBrowserPushNotificationPlatform(String title, String body) {}

void requestNotificationPermissionPlatform() {}
