import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'api_client.dart';
import 'foreground_notification.dart';

@pragma('vm:entry-point')
Future<void> abhayamPushBackground(RemoteMessage message) async {
  await Firebase.initializeApp();
  // Android displays the notification payload. Do not display a duplicate.
}

/// Android push only. Browser/iOS support needs their own Firebase app setup.
class PushService with WidgetsBindingObserver {
  PushService._();
  static final instance = PushService._();
  static final status = ValueNotifier<String>('Notifications not enabled');
  final foreground = StreamController<RemoteMessage>.broadcast();
  final _foregroundNotification = ForegroundNotification();
  final opened = StreamController<void>.broadcast();
  bool _ready = false;
  bool _starting = false;
  bool _busy = false;
  bool _loggingOut = false;
  bool _pendingOpen = false;
  bool _navigationReady = false;
  String? _deviceToken;
  String? _registeredToken;
  Timer? _retry;

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize() async {
    if (!supported || _ready || _starting) return;
    _starting = true;
    try {
      await Firebase.initializeApp();
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onBackgroundMessage(abhayamPushBackground);
      WidgetsBinding.instance.addObserver(this);
      supa.auth.beforeSignOut = detach;
      supa.auth.sessionChanges.stream.listen((_) {
        if (supa.auth.currentUser != null) {
          unawaited(register(requestPermission: true));
        }
      });
      FirebaseMessaging.instance.onTokenRefresh.listen(
        (token) {
          _deviceToken = token;
          unawaited(register());
        },
        onError: (_) {
          status.value = 'Notification token unavailable';
        },
      );
      FirebaseMessaging.onMessage.listen((message) {
        if (Api.token != null && !_loggingOut) {
          foreground.add(message);
          unawaited(_foregroundNotification.show(message));
        }
      });
      FirebaseMessaging.onMessageOpenedApp.listen((_) => _open());
      _ready = true;
      // An unavailable launch message must not prevent device registration.
      try {
        final initial = await FirebaseMessaging.instance.getInitialMessage();
        if (initial != null) _open();
      } catch (_) {}
      await register(requestPermission: true);
    } catch (_) {
      status.value = 'Unable to initialize notifications';
      _retry?.cancel();
      _retry = Timer(const Duration(minutes: 1), () => unawaited(initialize()));
    } finally {
      _starting = false;
    }
  }

  void _open() {
    if (Api.token == null || !_navigationReady) {
      _pendingOpen = true;
    } else {
      opened.add(null);
    }
  }

  void navigationReady() {
    _navigationReady = true;
    if (_pendingOpen && Api.token != null) {
      _pendingOpen = false;
      opened.add(null);
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    String auth,
    Map<String, dynamic> body,
  ) async {
    final response = await http
        .post(
          Uri.parse('${Api.base}$path'),
          headers: {
            'Authorization': 'Bearer $auth',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 401)
      throw const PushRegistrationException(
        'Sign in again to enable notifications',
      );
    if (response.statusCode < 200 || response.statusCode >= 300)
      throw const PushRegistrationException('Notification server unavailable');
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    if (result['success'] != true)
      throw const PushRegistrationException('Notification registration failed');
    return result;
  }

  Future<void> register({bool requestPermission = false}) async {
    if (!supported || _busy || _loggingOut) return;
    if (!_ready) {
      await initialize();
      return;
    }
    final auth = Api.token;
    if (auth == null || auth.isEmpty) return;
    _busy = true;
    try {
      final messaging = FirebaseMessaging.instance;
      var permission = await messaging.getNotificationSettings();
      if (requestPermission &&
          permission.authorizationStatus != AuthorizationStatus.authorized) {
        permission = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        status.value = 'Notifications disabled in Android settings';
        return;
      }
      final token = await messaging.getToken();
      if (token == null || token.isEmpty)
        throw const PushRegistrationException('Notification token unavailable');
      _deviceToken = token;
      if (_loggingOut || auth != Api.token) return;
      await _post('/fcm/save-token', auth, {'fcm_token': token});
      if (_loggingOut || auth != Api.token) {
        await _post('/fcm/remove-token', auth, {'fcm_token': token});
        return;
      }
      final oldToken = _registeredToken;
      _registeredToken = token;
      if (oldToken != null && oldToken != token) {
        try {
          await _post('/fcm/remove-token', auth, {'fcm_token': oldToken});
        } catch (_) {}
      }
      status.value = 'Notifications enabled on this device';
      _retry?.cancel();
    } catch (e) {
      status.value = e is PushRegistrationException
          ? e.message
          : 'Notification setup will retry when connected';
      _retry?.cancel();
      _retry = Timer(const Duration(minutes: 1), () => unawaited(register()));
    } finally {
      _busy = false;
      if (!_loggingOut && Api.token != null && auth != Api.token) {
        unawaited(register(requestPermission: true));
      }
    }
  }

  Future<void> detach() async {
    _loggingOut = true;
    _navigationReady = false;
    _pendingOpen = false;
    _retry?.cancel();
    final token = _deviceToken;
    final auth = Api.token;
    try {
      // Invalidate this FCM token even if the API is temporarily unreachable.
      if (auth != null) {
        try {
          await FirebaseMessaging.instance.deleteToken()
              .timeout(const Duration(seconds: 8));
        } catch (_) {}
        if (token != null) {
          try {
            await _post('/fcm/remove-token', auth, {'fcm_token': token});
          } catch (_) {}
        }
        try {
          await _post('/fcm/logout', auth, {});
        } catch (_) {}
      }
    } finally {
      _deviceToken = null;
      _registeredToken = null;
      _loggingOut = false;
      status.value = 'Notifications not enabled';
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(register());
  }
}

class PushRegistrationException implements Exception {
  final String message;
  const PushRegistrationException(this.message);
}
