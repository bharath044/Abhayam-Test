import 'dart:convert';
import 'package:abhayam_app/core/api_client.dart';
import 'package:abhayam_app/core/push_service.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  test('Launch-message failure does not block signed-in token registration', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final requests = <http.Request>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/firebase_messaging'), (call) async {
        if (call.method == 'Messaging#getInitialMessage') {
          throw PlatformException(code: 'launch_message_unavailable');
        }
        if (call.method == 'Messaging#getToken') return {'token': 'startup-device-token'};
        if (call.method == 'Messaging#getNotificationSettings') {
          return {'authorizationStatus': 1, 'alert': 1, 'announcement': 1,
            'badge': 1, 'carPlay': 1, 'lockScreen': 1, 'notificationCenter': 1,
            'showPreviews': 1, 'sound': 1, 'criticalAlert': 1,
            'timeSensitive': 1, 'providesAppNotificationSettings': 0};
        }
        return <String, dynamic>{};
      });
    await http.runWithClient(() async {
      await supa.auth.signInWithPassword(phone: 'test', password: 'test');
      await PushService.instance.initialize();
      expect(requests.where((r) => r.url.path.endsWith('/fcm/save-token')).length, 1);
      expect(PushService.status.value, 'Notifications enabled on this device');
      await supa.auth.signOut();
    }, () => MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/auth/login')) {
        return http.Response(jsonEncode({'token': 'a' * 64,
          'profile': {'id': 'startup-user', 'phone': 'test'}}), 200);
      }
      return http.Response('{"success":true}', 200);
    }));
  });
}
