import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'app_config.dart';

/// Background live-location for field executives.
/// Runs an Android foreground service (persistent notification) so location
/// keeps flowing to the backend API even when the app is backgrounded, the
/// screen is off, or the app is swiped away. Web is not supported.
class BgLocation {
  static const _kUserId = 'bg_user_id';
  static const _kAccess = 'bg_access_token';
  static const _kRefresh = 'bg_refresh_token';
  static const _kActive = 'bg_active';

  /// Save the logged-in field exec's session so the background isolate can auth.
  static Future<void> saveSession(
      String userId, String accessToken, String refreshToken) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kUserId, userId);
    await p.setString(_kAccess, accessToken);
    await p.setString(_kRefresh, refreshToken);
  }

  /// Configure the service once at app start (call from main).
  static Future<void> init() async {}

  /// Start sharing (field exec goes on duty).
  static Future<void> start() async {}

  /// Stop sharing (logout / off duty).
  static Future<void> stop() async {}
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async => true;

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
  }

  service.on('stopService').listen((_) => service.stopSelf());

  // push location every 30 seconds
  Timer.periodic(const Duration(seconds: 30), (timer) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!(p.getBool(BgLocation._kActive) ?? false)) {
        timer.cancel();
        service.stopSelf();
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.medium)
          .timeout(const Duration(seconds: 8));
      await _push(p, pos.latitude, pos.longitude);
    } catch (_) {}
  });
}

Future<void> _push(SharedPreferences p, double lat, double lng) async {
  final userId = p.getString(BgLocation._kUserId);
  final token = p.getString(BgLocation._kAccess);
  if (userId == null || token == null) return;

  final url = Uri.parse('${AppConfig.apiBaseUrl}/volunteers/$userId');
  final body = jsonEncode({
    'current_lat': lat,
    'current_lng': lng,
    'location_updated_at': DateTime.now().toUtc().toIso8601String(),
  });

  await http.patch(url, headers: _headers(token), body: body);
}

Map<String, String> _headers(String token) => {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
