import 'package:abhayam_app/core/foreground_notification.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  var allowed = true;
  var fail = false;
  late ForegroundNotification presenter;
  const message = RemoteMessage(messageId: 'fcm-one',
      notification: RemoteNotification(title: 'Request received', body: 'Your request is registered'));

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    allowed = true;
    fail = false;
    presenter = ForegroundNotification();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ForegroundNotification.channel, (call) async {
      calls.add(call);
      if (fail) throw PlatformException(code: 'notification_failed');
      return allowed;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ForegroundNotification.channel, null);
  });

  test('Foreground FCM requests native display and preserves its tap identity', () async {
    expect(await presenter.show(message), isTrue);
    expect(calls.single.method, 'showForeground');
    expect(calls.single.arguments, {
      'messageId': 'fcm-one', 'title': 'Request received', 'body': 'Your request is registered',
    });
  });

  test('Concurrent callbacks for the same FCM message display once', () async {
    expect(await Future.wait([presenter.show(message), presenter.show(message)]), [true, false]);
    expect(calls, hasLength(1));
    expect(await presenter.show(const RemoteMessage(messageId: 'fcm-two',
        notification: RemoteNotification(title: 'Request received', body: 'Your request is registered'))), isTrue);
    expect(calls, hasLength(2));
  });

  test('Silent data updates do not create notification cards', () async {
    expect(await presenter.show(const RemoteMessage(messageId: 'silent', data: {'status': 'sync'})), isFalse);
    expect(calls, isEmpty);
  });

  test('Permission denial and native errors do not crash or mark a message displayed', () async {
    allowed = false;
    expect(await presenter.show(message), isFalse);
    fail = true;
    expect(await presenter.show(message), isFalse);
    fail = false;
    allowed = true;
    expect(await presenter.show(message), isTrue);
  });

  test('Android-only display does not call the channel on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await presenter.show(message), isFalse);
    expect(calls, isEmpty);
  });
}
