import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Uses the same native notification card as background FCM messages.
class ForegroundNotification {
  static const channel = MethodChannel('abhayam/notifications');
  final Set<String> _shown = {};

  Future<bool> show(RemoteMessage message) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    final notification = message.notification;
    final id = message.messageId;
    // Silent data messages must remain silent. FCM supplies an ID for notification messages.
    if (notification == null || id == null || id.isEmpty ||
        ((notification.title ?? '').isEmpty && (notification.body ?? '').isEmpty)) {
      return false;
    }
    if (!_shown.add(id)) return false;
    if (_shown.length > 128) _shown.remove(_shown.first);
    try {
      final shown = await channel.invokeMethod<bool>('showForeground', {
        'messageId': id,
        'title': notification.title ?? 'Abhayam',
        'body': notification.body ?? '',
      }) ?? false;
      if (!shown) _shown.remove(id);
      return shown;
    } on PlatformException {
      _shown.remove(id);
      debugPrint('Unable to display foreground notification');
      return false;
    } on MissingPluginException {
      _shown.remove(id);
      return false;
    }
  }
}
