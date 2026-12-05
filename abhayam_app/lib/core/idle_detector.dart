import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services.dart';
import '../screens/login_screen.dart';
import 'theme.dart';

class IdleTimeoutDetector extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final Duration timeout;

  const IdleTimeoutDetector({
    super.key,
    required this.child,
    required this.navigatorKey,
    this.timeout = const Duration(days: 7),
  });

  @override
  State<IdleTimeoutDetector> createState() => _IdleTimeoutDetectorState();
}

class _IdleTimeoutDetectorState extends State<IdleTimeoutDetector> with WidgetsBindingObserver {
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLastActiveAndReset();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkLastActiveAndReset();
    }
  }

  Future<void> _checkLastActiveAndReset() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastActive = prefs.getInt('last_active_timestamp');
      final now = DateTime.now().millisecondsSinceEpoch;
      if (lastActive != null && lastActive > 0) {
        final elapsed = now - lastActive;
        const maxIdleMs = 7 * 24 * 3600 * 1000; // 7 days in milliseconds
        if (elapsed > maxIdleMs) {
          await _handleTimeout();
          return;
        }
      }
      await prefs.setInt('last_active_timestamp', now);
    } catch (_) {}
    _resetTimer();
  }

  void _resetTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(widget.timeout, _handleTimeout);
    SharedPreferences.getInstance().then((prefs) {
      prefs.setInt('last_active_timestamp', DateTime.now().millisecondsSinceEpoch);
    }).catchError((_) {});
  }

  Future<void> _handleTimeout() async {
    if (supa.auth.currentUser != null || AuthService.demoSessionProfile != null || Api.token != null) {
      unawaited(AuthService.signOut());

      final nav = widget.navigatorKey.currentState;
      if (nav != null) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );

        // No banner shown on logout
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetTimer(),
      onPointerMove: (_) => _resetTimer(),
      onPointerHover: (_) => _resetTimer(),
      onPointerSignal: (_) => _resetTimer(),
      child: widget.child,
    );
  }
}
