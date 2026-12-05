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
  test(
    'Android registration respects permission, rotation, and authenticated logout',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});
      var permission = 0; // denied
      var token = 'test-device-token-one';
      final platformCalls = <String>[];
      final requests = <http.Request>[];
      const channel = MethodChannel('plugins.flutter.io/firebase_messaging');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            platformCalls.add(call.method);
            switch (call.method) {
              case 'Messaging#getInitialMessage':
                return null;
              case 'Messaging#getToken':
                return {'token': token};
              case 'Messaging#getNotificationSettings':
              case 'Messaging#requestPermission':
                return {
                  'authorizationStatus': permission,
                  'alert': 1,
                  'announcement': 1,
                  'badge': 1,
                  'carPlay': 1,
                  'lockScreen': 1,
                  'notificationCenter': 1,
                  'showPreviews': 1,
                  'sound': 1,
                  'criticalAlert': 1,
                  'timeSensitive': 1,
                  'providesAppNotificationSettings': 0,
                };
              default:
                return <String, dynamic>{};
            }
          });
      await http.runWithClient(
        () async {
          // No logged-in user: no token registration or permission prompt.
          await PushService.instance.initialize();
          expect(requests, isEmpty);
          expect(platformCalls, isNot(contains('Messaging#requestPermission')));
          await supa.auth.signInWithPassword(phone: 'test', password: 'test');
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(
            requests.where((r) => r.url.path.endsWith('/fcm/save-token')),
            isEmpty,
          );
          expect(PushService.status.value, contains('disabled'));
          permission = 1; // authorized
          await PushService.instance.register(requestPermission: true);
          var saves = requests
              .where((r) => r.url.path.endsWith('/fcm/save-token'))
              .toList();
          expect(saves.length, 1);
          expect(jsonDecode(saves.single.body), {'fcm_token': token});
          expect(saves.single.headers['Authorization'], 'Bearer ${'a' * 64}');
          expect(PushService.status.value, contains('enabled'));
          token = 'test-device-token-two';
          await PushService.instance.register();
          final removals = requests
              .where((r) => r.url.path.endsWith('/fcm/remove-token'))
              .toList();
          expect(
            jsonDecode(removals.single.body)['fcm_token'],
            'test-device-token-one',
          );
          await supa.auth.signOut();
          expect(platformCalls, contains('Messaging#deleteToken'));
          expect(requests.last.url.path, endsWith('/fcm/logout'));
          expect(requests.last.headers['Authorization'], 'Bearer ${'a' * 64}');
          expect(Api.token, isNull);
          final count = requests.length;
          await PushService.instance.register();
          expect(requests.length, count);
        },
        () => MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/auth/login')) {
            return http.Response(
              jsonEncode({
                'token': 'a' * 64,
                'profile': {'id': 'test-user', 'phone': 'test'},
              }),
              200,
            );
          }
          return http.Response('{"success":true}', 200);
        }),
      );
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
