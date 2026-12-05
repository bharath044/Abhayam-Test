import 'dart:ui';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/theme.dart';
import 'core/bg_location.dart';
import 'core/services.dart';
import 'core/widgets.dart';
import 'core/idle_detector.dart';
import 'screens/splash_screen.dart';
import 'core/push_service.dart';
import 'screens/notifications_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('GLOBAL FLUTTER ERROR: ${details.exceptionAsString()}');
  };
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Center(
        child: Text(
          'Display Error: ${details.exceptionAsString()}',
          style: const TextStyle(color: Colors.red, fontSize: 12),
        ),
      ),
    );
  };
  runApp(const AbhayamApp());
  void openAlerts() {
    // Wait for login/splash navigation to settle before opening the user's alerts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (supa.auth.currentUser != null) {
        rootNavigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
      }
    });
  }
  PushService.instance.opened.stream.listen((_) => openAlerts());
}

Future<void> _initializeSession() async {
  // Paint the splash before touching storage or initializing plugins.
  await supa.auth.restore();
  await BgLocation.init();
  AuthService.initSessionMonitor(rootNavigatorKey);
  SoundService.requestPermission();
  SosService.liveQueueStream().listen((_) {});
  unawaited(PushService.instance.initialize());
}

class AbhayamApp extends StatelessWidget {
  const AbhayamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return IdleTimeoutDetector(
      navigatorKey: rootNavigatorKey,
      timeout: const Duration(days: 7),
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        scaffoldMessengerKey: rootMessengerKey,
        title: 'ABHAYAM',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        scrollBehavior: AppScrollBehavior(),
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(
                (mq.textScaler.scale(1.0) * 0.93).clamp(0.85, 1.15),
              ),
            ),
            // Android uses its system notifications without an in-app banner.
            child: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                ? (child ?? const SizedBox())
                : GlobalRealtimeAlertOverlay(child: child ?? const SizedBox()),
          );
        },
        home: SplashScreen(initialize: _initializeSession),
      ),
    );
  }
}

