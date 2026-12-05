import '../core/async_ui.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import 'login_screen.dart';
import 'role_router.dart';
import 'case_detail_screen.dart';

/// Clean, modern splash screen showing exclusively the ABHAYAM logo and brand name
/// with smooth entrance scale, fade, and gentle pulse effects.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.initialize});
  final Future<void> Function()? initialize;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  Timer? _timer;
  bool _navigating = false;
  bool _startupFailed = false;
  late final AnimationController _enterController;
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideTextAnimation;
  late final Animation<double> _fadeTextAnimation;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    // Entrance animation
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _scaleAnimation = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOutBack,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeIn),
    );

    _slideTextAnimation = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _enterController,
        curve: const Interval(0.3, 0.95, curve: Curves.easeOutCubic),
      ),
    );

    _fadeTextAnimation = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.3, 0.95, curve: Curves.easeIn),
    );

    // Gentle continuous scale pulse.
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    _pulseAnimation = Tween<double>(begin: 0.98, end: 1.02).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOutSine,
      ),
    );

    _enterController.forward().then((_) {
      if (mounted) {
        _pulseController.repeat(reverse: true);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) => _next());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _enterController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    _timer?.cancel();
    if (!mounted || _navigating) return;
    _navigating = true;
    if (_startupFailed) setState(() => _startupFailed = false);
    final startTime = DateTime.now();
    try {
      await widget.initialize?.call();
    } catch (_) {
      if (mounted) setState(() { _startupFailed = true; _navigating = false; });
      return;
    }

    final elapsed = DateTime.now().difference(startTime).inMilliseconds;
    final remaining = 2500 - elapsed;
    if (remaining > 0) {
      await Future.delayed(Duration(milliseconds: remaining));
    }

    if (!mounted) return;

    // Check for Deep Link parameters (e.g. ?case_id=REQ-xxx&action=feedback)
    try {
      final uri = Uri.base;
      final caseId =
          uri.queryParameters['case_id'] ?? uri.queryParameters['caseId'];
      final isFeedbackAction = uri.queryParameters['action'] == 'feedback';

      if (caseId != null && caseId.isNotEmpty) {
        final row = await supa
            .from('sos_cases')
            .select()
            .or('id.eq.,case_number.eq.')
            .maybeSingle();
        if (row != null && mounted) {
          final targetCase = SosCase.fromJson(row);
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => CaseDetailScreen(
                sosCase: targetCase,
                initialShowFeedback: isFeedbackAction || true,
              ),
            ),
          );
          return;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    final next =
        AuthService.user == null ? const LoginScreen() : const RoleRouter();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _startupFailed ? Center(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Unable to start the app. Please try again.'),
          TextButton(onPressed: _next, child: const Text('Retry')),
        ],
      )) : GestureDetector(
        onTap: _next,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          // Match the original logo's white canvas so no rectangular edge shows.
          // Keep launcher and notification assets independent of this screen.
          color: Colors.white,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Original logo with scale/fade only; no background shadow.
                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: AnimatedBuilder(
                            animation: _pulseAnimation,
                            builder: (context, child) {
                              return Transform.scale(
                                scale: _pulseAnimation.value,
                                child: child,
                              );
                            },
                            child: Image.asset(
                              'assets/images/logo.png',
                              height: 180,
                              width: 180,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.shield,
                                color: AppColors.navy,
                                size: 110,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Brand Name & Subtitle with smooth slide-up + fade
                      SlideTransition(
                        position: _slideTextAnimation,
                        child: FadeTransition(
                          opacity: _fadeTextAnimation,
                          child: Column(
                            children: [
                              Text(
                                'ABHAYAM',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 4.0,
                                  color: const Color(0xFF1B2A5B),
                                  shadows: [
                                    Shadow(
                                      color: const Color(0xFF1B2A5B)
                                          .withValues(alpha: 0.12),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Elder Healthcare & Support Network',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.2,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 52),

                      // Subtle modern loading indicator
                      FadeTransition(
                        opacity: _fadeTextAnimation,
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: AppProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              const Color(0xFF1B2A5B).withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
